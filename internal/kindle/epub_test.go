package kindle

import (
	"archive/zip"
	"bytes"
	"image"
	"image/color"
	"image/jpeg"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// writeCBZ builds a comic archive whose entries are named in an order that
// only a natural sort gets right (page2 before page10).
func writeCBZ(t *testing.T, dir string, pages map[string][2]int) string {
	t.Helper()
	path := filepath.Join(dir, "book.cbz")
	f, err := os.Create(path)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	zw := zip.NewWriter(f)
	for name, wh := range pages {
		img := image.NewRGBA(image.Rect(0, 0, wh[0], wh[1]))
		for x := 0; x < wh[0]; x++ {
			for y := 0; y < wh[1]; y++ {
				img.Set(x, y, color.RGBA{uint8(x % 256), uint8(y % 256), 0x40, 0xff})
			}
		}
		var buf bytes.Buffer
		if err := jpeg.Encode(&buf, img, &jpeg.Options{Quality: 90}); err != nil {
			t.Fatal(err)
		}
		w, err := zw.Create(name)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := w.Write(buf.Bytes()); err != nil {
			t.Fatal(err)
		}
	}
	if err := zw.Close(); err != nil {
		t.Fatal(err)
	}
	return path
}

func readZipEntry(t *testing.T, zr *zip.ReadCloser, name string) string {
	t.Helper()
	for _, f := range zr.File {
		if f.Name == name {
			rc, err := f.Open()
			if err != nil {
				t.Fatal(err)
			}
			defer rc.Close()
			b, err := io.ReadAll(rc)
			if err != nil {
				t.Fatal(err)
			}
			return string(b)
		}
	}
	t.Fatalf("entry %q missing from EPUB", name)
	return ""
}

func TestBuildEPUB(t *testing.T) {
	dir := t.TempDir()
	// Distinct widths let the test prove which page landed in which document.
	cbz := writeCBZ(t, dir, map[string][2]int{
		"page1.jpg":  {100, 200},
		"page2.jpg":  {110, 200},
		"page10.jpg": {120, 200},
	})

	res, err := BuildEPUB(cbz, dir, Options{
		Title:    "Test & <Volume>",
		Author:   "Someone",
		Language: "jpn",
		MaxDim:   -1, // leave the pixel sizes alone so they can be asserted
	})
	if err != nil {
		t.Fatal(err)
	}
	defer os.Remove(res.Path)
	if res.Pages != 3 {
		t.Fatalf("pages = %d, want 3", res.Pages)
	}

	zr, err := zip.OpenReader(res.Path)
	if err != nil {
		t.Fatal(err)
	}
	defer zr.Close()

	// The container spec requires mimetype first and uncompressed.
	if zr.File[0].Name != "mimetype" {
		t.Errorf("first entry = %q, want mimetype", zr.File[0].Name)
	}
	if zr.File[0].Method != zip.Store {
		t.Error("mimetype must be stored, not deflated")
	}
	if got := readZipEntry(t, zr, "mimetype"); got != "application/epub+zip" {
		t.Errorf("mimetype = %q", got)
	}
	readZipEntry(t, zr, "META-INF/container.xml")
	readZipEntry(t, zr, "OEBPS/nav.xhtml")

	opf := readZipEntry(t, zr, "OEBPS/content.opf")

	// The two mechanisms that make this read as manga.
	if !strings.Contains(opf, `<spine page-progression-direction="rtl">`) {
		t.Error("spine is missing page-progression-direction=rtl")
	}
	// The attribute is only valid on <spine>; make sure it did not also land on
	// <package>, which is what the original spec for this feature asked for and
	// what no reading system honours.
	if start := strings.Index(opf, "<package"); start >= 0 {
		pkgTag := opf[start:]
		pkgTag = pkgTag[:strings.Index(pkgTag, ">")+1]
		if strings.Contains(pkgTag, "page-progression-direction") {
			t.Error("page-progression-direction must not be on <package>")
		}
	}
	for _, want := range []string{
		`<meta property="rendition:layout">pre-paginated</meta>`,
		`<meta name="primary-writing-mode" content="horizontal-rl"/>`,
		`<meta name="book-type" content="comic"/>`,
		`<dc:language>ja</dc:language>`,
		`properties="cover-image"`,
	} {
		if !strings.Contains(opf, want) {
			t.Errorf("content.opf is missing %s", want)
		}
	}
	// Title text must be escaped, not injected raw.
	if !strings.Contains(opf, `<dc:title>Test &amp; &lt;Volume&gt;</dc:title>`) {
		t.Error("title was not XML-escaped")
	}

	// Page order follows the reader's natural sort: page1, page2, page10.
	for i, wantWidth := range []string{"100", "110", "120"} {
		doc := readZipEntry(t, zr, docName(i+1))
		if !strings.Contains(doc, `content="width=`+wantWidth+`, height=200"`) {
			t.Errorf("page %d viewport: want width %s, got:\n%s", i+1, wantWidth, doc)
		}
		if !strings.Contains(doc, `viewBox="0 0 `+wantWidth+` 200"`) {
			t.Errorf("page %d svg viewBox: want width %s", i+1, wantWidth)
		}
	}

	// Already-compressed JPEGs are stored, not deflated again.
	for _, f := range zr.File {
		if strings.HasPrefix(f.Name, "OEBPS/images/") && f.Method != zip.Store {
			t.Errorf("%s should be stored", f.Name)
		}
	}
}

func docName(n int) string {
	switch n {
	case 1:
		return "OEBPS/page_0001.xhtml"
	case 2:
		return "OEBPS/page_0002.xhtml"
	default:
		return "OEBPS/page_0003.xhtml"
	}
}

func TestBuildEPUBDownscales(t *testing.T) {
	dir := t.TempDir()
	cbz := writeCBZ(t, dir, map[string][2]int{"001.png": {3000, 4000}})

	res, err := BuildEPUB(cbz, dir, Options{Title: "Big", MaxDim: 800})
	if err != nil {
		t.Fatal(err)
	}
	defer os.Remove(res.Path)

	zr, err := zip.OpenReader(res.Path)
	if err != nil {
		t.Fatal(err)
	}
	defer zr.Close()
	doc := readZipEntry(t, zr, "OEBPS/page_0001.xhtml")
	// 3000x4000 fitted into 800x800 is 600x800.
	if !strings.Contains(doc, `content="width=600, height=800"`) {
		t.Errorf("page was not downscaled to fit 800px:\n%s", doc)
	}
}

func TestBuildEPUBNoPages(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "empty.cbz")
	f, _ := os.Create(path)
	zw := zip.NewWriter(f)
	w, _ := zw.Create("readme.txt")
	w.Write([]byte("no images here"))
	zw.Close()
	f.Close()

	if _, err := BuildEPUB(path, dir, Options{}); err == nil {
		t.Fatal("expected an error for an archive with no page images")
	}
	// A failed build must not leave its temp file behind.
	entries, _ := os.ReadDir(dir)
	for _, e := range entries {
		if strings.HasPrefix(e.Name(), "kindle-") {
			t.Errorf("leaked temp file %s", e.Name())
		}
	}
}

func TestEncryptRoundTrip(t *testing.T) {
	key := bytes.Repeat([]byte{0x11}, 32)
	plain := []byte(`{"adp_token":"secret"}`)

	sealed, err := encrypt(key, plain)
	if err != nil {
		t.Fatal(err)
	}
	if bytes.Contains(sealed, []byte("secret")) {
		t.Fatal("ciphertext still contains the plaintext")
	}
	got, err := decrypt(key, sealed)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(got, plain) {
		t.Fatalf("round trip = %q, want %q", got, plain)
	}

	// A replaced kindle.key must fail cleanly rather than return garbage.
	if _, err := decrypt(bytes.Repeat([]byte{0x22}, 32), sealed); err == nil {
		t.Error("decrypt with the wrong key should fail")
	}
	if _, err := decrypt(key, sealed[:4]); err == nil {
		t.Error("decrypt of a truncated value should fail")
	}
	if _, err := encrypt([]byte("short"), plain); err == nil {
		t.Error("a non-32-byte key should be rejected")
	}
}
