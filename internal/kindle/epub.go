// Package kindle converts comic archives into Kindle-ready EPUBs and delivers
// them to a user's devices through Amazon's Send to Kindle service.
//
// Kindle does not accept CBZ, so the conversion is the substance of the
// feature: each page becomes one pre-paginated XHTML document in an EPUB 3
// whose spine progresses right-to-left, which is how Amazon's converter
// recognises manga and what makes page turns land on the correct neighbour.
package kindle

import (
	"archive/zip"
	"bytes"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"image"
	"image/jpeg"
	"io"
	"os"
	"path"
	"strings"
	"time"

	"github.com/disintegration/imaging"

	"incipit/internal/reader"

	// Page images come in whatever the scanner produced, so every decoder the
	// CBZ reader supports has to be registered here too. (Importing reader
	// already pulls them in; the explicit imports keep that from being an
	// accident waiting to be broken by an unrelated refactor.)
	_ "image/gif"
	_ "image/png"

	_ "golang.org/x/image/bmp"
	_ "golang.org/x/image/webp"
)

// Conversion defaults. The long-edge cap is the one knob that matters: it
// decides both the upload size and how sharp the page looks on a modern
// high-DPI Kindle. 1600px is comfortably above the 1448px short edge of a
// Paperwhite/Oasis panel while keeping a 300-page volume well inside Amazon's
// 200 MB ceiling.
const (
	DefaultMaxDim  = 1600
	DefaultQuality = 82

	// MaxUploadBytes is Amazon's documented limit for a Send to Kindle upload.
	MaxUploadBytes = 200 << 20
)

// Options configures a conversion.
type Options struct {
	Title    string
	Author   string
	Language string // Calibre language code (e.g. "jpn"); mapped to BCP 47

	MaxDim    int  // long-edge cap in pixels; 0 = DefaultMaxDim, negative = leave alone
	Quality   int  // JPEG quality; 0 = DefaultQuality
	Grayscale bool // convert pages to grayscale (smaller, but lossy on colour pages)

	// Recompress re-encodes pages that would otherwise be copied through
	// untouched. It exists only to shrink a book that does not fit the upload
	// limit: it trades a generation of JPEG loss for a smaller file while
	// keeping the page's resolution, which is the part that decides whether
	// small lettering stays readable.
	Recompress bool

	// OnPage is called after each page is converted, for progress reporting.
	OnPage func(done, total int)
}

func (o Options) maxDim() int {
	if o.MaxDim == 0 {
		return DefaultMaxDim
	}
	if o.MaxDim < 0 {
		return 0
	}
	return o.MaxDim
}

func (o Options) quality() int {
	if o.Quality <= 0 {
		return DefaultQuality
	}
	return o.Quality
}

// Result describes a built EPUB.
type Result struct {
	Path  string // temp file; the caller removes it
	Size  int64
	Pages int
}

// BuildEPUB converts the CBZ at cbzPath into a right-to-left fixed-layout EPUB
// written to a new file under tmpDir. The caller owns the file and must remove
// it. It returns an error when the archive holds no readable pages.
func BuildEPUB(cbzPath, tmpDir string, opt Options) (*Result, error) {
	// Page order comes from the CBZ reader so the EPUB's page 1 is the same
	// page 1 the in-browser reader shows (natural sort, so page2 < page10).
	names, err := reader.Pages(cbzPath)
	if err != nil {
		return nil, fmt.Errorf("read archive: %w", err)
	}
	if len(names) == 0 {
		return nil, fmt.Errorf("no page images in %s", path.Base(cbzPath))
	}

	// Open the archive once and index it, rather than reopening per page as the
	// single-page read path does: a 300-page volume is 300 central-directory
	// parses otherwise.
	zr, err := zip.OpenReader(cbzPath)
	if err != nil {
		return nil, err
	}
	defer zr.Close()
	entries := make(map[string]*zip.File, len(zr.File))
	for _, f := range zr.File {
		entries[f.Name] = f
	}

	out, err := os.CreateTemp(tmpDir, "kindle-*.epub")
	if err != nil {
		return nil, err
	}
	// Any failure past this point leaves a temp file behind; clean it up and
	// only hand the caller a file it has to remove on success.
	ok := false
	defer func() {
		if !ok {
			out.Close()
			os.Remove(out.Name())
		}
	}()

	zw := zip.NewWriter(out)

	if err := writeMimetype(zw); err != nil {
		return nil, err
	}
	if err := writeDeflated(zw, "META-INF/container.xml", []byte(containerXML)); err != nil {
		return nil, err
	}

	pages := make([]pageInfo, 0, len(names))
	for i, name := range names {
		f := entries[name]
		if f == nil {
			continue // listed by the reader but gone from the index; skip it
		}
		data, width, height, err := renderPage(f, opt)
		if err != nil {
			// One unreadable page should not sink a 400-page volume.
			continue
		}
		p := pageInfo{
			Index:  len(pages) + 1,
			Width:  width,
			Height: height,
		}
		p.Image = fmt.Sprintf("images/%04d.jpg", p.Index)
		p.Doc = fmt.Sprintf("page_%04d.xhtml", p.Index)

		// JPEG is already compressed; deflating it again costs CPU for nothing,
		// and on a 400-page volume that is most of the conversion's work.
		if err := writeStored(zw, "OEBPS/"+p.Image, data); err != nil {
			return nil, err
		}
		if err := writeDeflated(zw, "OEBPS/"+p.Doc, []byte(pageXHTML(p))); err != nil {
			return nil, err
		}
		pages = append(pages, p)
		if opt.OnPage != nil {
			opt.OnPage(i+1, len(names))
		}
	}
	if len(pages) == 0 {
		return nil, fmt.Errorf("no decodable pages in %s", path.Base(cbzPath))
	}

	if err := writeDeflated(zw, "OEBPS/nav.xhtml", []byte(navXHTML(pages[0]))); err != nil {
		return nil, err
	}
	if err := writeDeflated(zw, "OEBPS/content.opf", []byte(contentOPF(opt, pages))); err != nil {
		return nil, err
	}
	if err := zw.Close(); err != nil {
		return nil, err
	}
	info, err := out.Stat()
	if err != nil {
		return nil, err
	}
	if err := out.Close(); err != nil {
		return nil, err
	}
	ok = true
	return &Result{Path: out.Name(), Size: info.Size(), Pages: len(pages)}, nil
}

type pageInfo struct {
	Index         int
	Width, Height int
	Image         string // href relative to OEBPS/
	Doc           string
}

// renderPage produces the JPEG bytes and pixel size for one page.
//
// A page that is already a JPEG no larger than the cap is copied through
// untouched. Re-encoding it would be the worst of both worlds: a second
// generation of JPEG loss *and* a bigger file, since these archives are
// typically already saved at a lower quality than we would pick. Only pages
// that actually need work get decoded.
func renderPage(f *zip.File, opt Options) ([]byte, int, int, error) {
	raw, err := readAll(f)
	if err != nil {
		return nil, 0, 0, err
	}
	// DecodeConfig reads just the header, so the fast path never pays for a
	// full decode.
	cfg, format, err := image.DecodeConfig(bytes.NewReader(raw))
	if err != nil {
		return nil, 0, 0, err
	}
	m := opt.maxDim()
	oversized := m > 0 && (cfg.Width > m || cfg.Height > m)
	if format == "jpeg" && !oversized && !opt.Grayscale && !opt.Recompress {
		return raw, cfg.Width, cfg.Height, nil
	}

	img, _, err := image.Decode(bytes.NewReader(raw))
	if err != nil {
		return nil, 0, 0, err
	}
	if opt.Grayscale {
		img = imaging.Grayscale(img)
	}
	if oversized {
		img = imaging.Fit(img, m, m, imaging.Lanczos)
	}
	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, img, &jpeg.Options{Quality: opt.quality()}); err != nil {
		return nil, 0, 0, err
	}
	b := img.Bounds()
	return buf.Bytes(), b.Dx(), b.Dy(), nil
}

func readAll(f *zip.File) ([]byte, error) {
	rc, err := f.Open()
	if err != nil {
		return nil, err
	}
	defer rc.Close()
	return io.ReadAll(rc)
}

// writeMimetype writes the uncompressed "mimetype" entry the EPUB container
// spec requires to come first.
func writeMimetype(zw *zip.Writer) error {
	w, err := zw.CreateHeader(&zip.FileHeader{Name: "mimetype", Method: zip.Store})
	if err != nil {
		return err
	}
	_, err = w.Write([]byte("application/epub+zip"))
	return err
}

func writeDeflated(zw *zip.Writer, name string, data []byte) error {
	w, err := zw.CreateHeader(&zip.FileHeader{Name: name, Method: zip.Deflate})
	if err != nil {
		return err
	}
	_, err = w.Write(data)
	return err
}

func writeStored(zw *zip.Writer, name string, data []byte) error {
	w, err := zw.CreateHeader(&zip.FileHeader{Name: name, Method: zip.Store})
	if err != nil {
		return err
	}
	_, err = w.Write(data)
	return err
}

const containerXML = `<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
`

// pageXHTML renders one page as a pre-paginated document. The image is wrapped
// in an SVG sized to the page's own pixel dimensions: that is what makes a
// fixed-layout reader scale the page to the screen instead of cropping or
// scrolling it, and it is the shape Amazon's own comic pipeline expects.
func pageXHTML(p pageInfo) string {
	return fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <head>
    <meta charset="utf-8"/>
    <title>%d</title>
    <meta name="viewport" content="width=%d, height=%d"/>
    <style type="text/css">
      html, body { margin: 0; padding: 0; height: 100%%; background: #000; }
      svg { display: block; width: 100%%; height: 100%%; }
    </style>
  </head>
  <body>
    <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
         width="100%%" height="100%%" viewBox="0 0 %d %d" preserveAspectRatio="xMidYMid meet">
      <image width="%d" height="%d" xlink:href="%s"/>
    </svg>
  </body>
</html>
`, p.Index, p.Width, p.Height, p.Width, p.Height, p.Width, p.Height, p.Image)
}

// navXHTML is the EPUB 3 navigation document. A comic has no chapters worth
// listing, so it carries a single "start here" entry — enough to be valid
// without bloating the package with one <li> per page.
func navXHTML(first pageInfo) string {
	return fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <head><meta charset="utf-8"/><title>Contents</title></head>
  <body>
    <nav epub:type="toc" id="toc">
      <h1>Contents</h1>
      <ol><li><a href="%s">Start</a></li></ol>
    </nav>
    <nav epub:type="landmarks" hidden="hidden">
      <ol><li><a epub:type="bodymatter" href="%s">Start</a></li></ol>
    </nav>
  </body>
</html>
`, first.Doc, first.Doc)
}

// contentOPF builds the package document.
//
// Two separate mechanisms make this read as manga, and both are needed:
//   - page-progression-direction="rtl" on <spine> is the EPUB 3 standard way to
//     say the pages run right-to-left. It is only valid on <spine>.
//   - the legacy <meta name="primary-writing-mode"> / "book-type" pair is what
//     Amazon's converter actually reads to pick its comic presentation (virtual
//     panels, zero margins, two-page spreads).
func contentOPF(opt Options, pages []pageInfo) string {
	var b strings.Builder
	title := opt.Title
	if title == "" {
		title = "Untitled"
	}
	b.WriteString(`<?xml version="1.0" encoding="UTF-8"?>` + "\n")
	b.WriteString(`<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid">` + "\n")
	b.WriteString(`  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">` + "\n")
	fmt.Fprintf(&b, "    <dc:identifier id=\"bookid\">urn:uuid:%s</dc:identifier>\n", newUUID())
	fmt.Fprintf(&b, "    <dc:title>%s</dc:title>\n", xmlEsc(title))
	if opt.Author != "" {
		fmt.Fprintf(&b, "    <dc:creator>%s</dc:creator>\n", xmlEsc(opt.Author))
	}
	fmt.Fprintf(&b, "    <dc:language>%s</dc:language>\n", bcp47(opt.Language))
	fmt.Fprintf(&b, "    <meta property=\"dcterms:modified\">%s</meta>\n", time.Now().UTC().Format("2006-01-02T15:04:05Z"))
	b.WriteString(`    <meta property="rendition:layout">pre-paginated</meta>` + "\n")
	b.WriteString(`    <meta property="rendition:orientation">auto</meta>` + "\n")
	b.WriteString(`    <meta property="rendition:spread">landscape</meta>` + "\n")
	// Kindle-specific hints (the deprecated-but-honoured meta form).
	b.WriteString(`    <meta name="primary-writing-mode" content="horizontal-rl"/>` + "\n")
	b.WriteString(`    <meta name="book-type" content="comic"/>` + "\n")
	b.WriteString(`    <meta name="fixed-layout" content="true"/>` + "\n")
	b.WriteString(`    <meta name="zero-gutter" content="true"/>` + "\n")
	b.WriteString(`    <meta name="zero-margin" content="true"/>` + "\n")
	fmt.Fprintf(&b, "    <meta name=\"original-resolution\" content=\"%dx%d\"/>\n", pages[0].Width, pages[0].Height)
	b.WriteString(`    <meta name="cover" content="img-0001"/>` + "\n")
	b.WriteString("  </metadata>\n")

	b.WriteString("  <manifest>\n")
	b.WriteString(`    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>` + "\n")
	for i, p := range pages {
		props := ""
		if i == 0 {
			props = ` properties="cover-image"`
		}
		fmt.Fprintf(&b, "    <item id=\"img-%04d\" href=\"%s\" media-type=\"image/jpeg\"%s/>\n", p.Index, p.Image, props)
		fmt.Fprintf(&b, "    <item id=\"page-%04d\" href=\"%s\" media-type=\"application/xhtml+xml\" properties=\"svg\"/>\n", p.Index, p.Doc)
	}
	b.WriteString("  </manifest>\n")

	b.WriteString(`  <spine page-progression-direction="rtl">` + "\n")
	for _, p := range pages {
		fmt.Fprintf(&b, "    <itemref idref=\"page-%04d\"/>\n", p.Index)
	}
	b.WriteString("  </spine>\n")
	b.WriteString("</package>\n")
	return b.String()
}

// xmlEsc escapes text for an XML element body.
func xmlEsc(s string) string {
	r := strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", `"`, "&quot;", "'", "&apos;")
	return r.Replace(s)
}

// bcp47 maps the ISO 639-2 codes Calibre stores onto the BCP 47 tags EPUB
// wants, for the handful this library actually contains.
func bcp47(code string) string {
	switch strings.ToLower(strings.TrimSpace(code)) {
	case "jpn", "ja":
		return "ja"
	case "eng", "en":
		return "en"
	case "zho", "chi", "zh":
		return "zh"
	case "kor", "ko":
		return "ko"
	case "":
		return "ja"
	default:
		return code
	}
}

func newUUID() string {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "00000000-0000-4000-8000-000000000000"
	}
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	h := hex.EncodeToString(b[:])
	return h[0:8] + "-" + h[8:12] + "-" + h[12:16] + "-" + h[16:20] + "-" + h[20:32]
}
