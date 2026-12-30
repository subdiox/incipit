import UIKit

/// The curl controller and its spine move as one sheet of paper inside a single zoom surface.
final class BookZoomController: UIViewController, UIScrollViewDelegate {
    let pages: UIPageViewController
    private let layout: BookLayout
    private let model: ReaderModel
    private let canvas = UIScrollView()
    private let book = UIView()
    private var neighbor: LeafController?
    private var startedAtRest = true
    private var lastSize = CGSize.zero

    var turning = false {
        didSet {
            canvas.pinchGestureRecognizer?.isEnabled = !turning
            if !turning { viewIfLoaded?.setNeedsLayout() }
        }
    }
    var zoomed: Bool { canvas.isZooming || abs(canvas.zoomScale - 1) > 0.001 }

    init(pages: UIPageViewController, layout: BookLayout, model: ReaderModel) {
        self.pages = pages
        self.layout = layout
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.showsVerticalScrollIndicator = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.bouncesZoom = false
        canvas.minimumZoomScale = !layout.spread && layout.count > 1 ? 0.5 : 1
        canvas.maximumZoomScale = layout.overview ? 2 : 6
        canvas.panGestureRecognizer.isEnabled = false
        canvas.delegate = self
        view.addSubview(canvas)
        canvas.addSubview(book)
        addChild(pages)
        // The paper frame limits touches, not the turning leaf. Clip at the
        // viewport so UIKit can draw the fold over the black background.
        pages.view.clipsToBounds = false
        book.addSubview(pages.view)
        pages.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if lastSize != view.bounds.size {
            lastSize = view.bounds.size
            resetZoom()
            canvas.frame = view.bounds
            book.frame = canvas.bounds
            canvas.contentSize = lastSize
        }
        updatePaperFrame()
    }

    private func updatePaperFrame() {
        // Changing UIKit's snapshot geometry mid-turn makes the backside jump.
        guard !turning, neighbor == nil else { return }
        let sizes = pages.viewControllers?.compactMap { ($0 as? LeafController)?.imageSize } ?? []
        let frame = layout.paperFrame(in: book.bounds, images: sizes)
        if pages.view.frame != frame { pages.view.frame = frame }
    }

    func resetZoom() {
        guard isViewLoaded else { return }
        canvas.setZoomScale(1, animated: false)
        canvas.contentOffset = .zero
        removeNeighbor()
        setZoomInteraction(false)
    }

    func toggleZoom(at tap: UITapGestureRecognizer) {
        guard !turning else { return }
        model.controls = false
        let animated = !UIAccessibility.isReduceMotionEnabled
        if zoomed {
            canvas.setZoomScale(1, animated: animated)
        } else if layout.overview {
            selectPage(at: tap.location(in: book).x)
        } else {
            let focus = tap.location(in: book)
            let size = CGSize(width: canvas.bounds.width / 2.5, height: canvas.bounds.height / 2.5)
            let target = CGRect(x: focus.x - size.width / 2, y: focus.y - size.height / 2,
                                width: size.width, height: size.height)
            canvas.zoom(to: target, animated: animated)
        }
    }

    func selectPage(at x: CGFloat) {
        let slots = layout.slots(at: model.page)
        let slot = abs(x - book.bounds.midX) < 1 ? model.page : slots[x < book.bounds.midX ? 0 : 1]
        if (0..<layout.count).contains(slot) { model.page = slot }
        model.controls = false
        model.showingOverview = false
    }

    private func setZoomInteraction(_ active: Bool) {
        for gesture in pages.gestureRecognizers where !(gesture is UITapGestureRecognizer) {
            if gesture.isEnabled == active { gesture.isEnabled = !active }
        }
        canvas.panGestureRecognizer.isEnabled = canvas.zoomScale > 1.001
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { book }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        startedAtRest = scrollView.zoomScale <= 1.001
        model.controls = false
        setZoomInteraction(true)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let scale = scrollView.zoomScale
        let size = scrollView.bounds.size
        let shrinking = scale < 1 && !layout.spread && startedAtRest
        if shrinking && neighbor == nil { revealNeighbor() }
        if !shrinking { removeNeighbor() }
        let openOnLeft = shrinking && layout.asOverview.slots(at: model.page).first == model.page
        let extra = max(0, 1 - scale)
        if !layout.spread, let current = pages.viewControllers?.first as? LeafController {
            current.setOverviewProgress(shrinking ? min(1, extra * 2) : 0)
        }
        book.frame.origin = CGPoint(x: extra * size.width * (shrinking ? (openOnLeft ? 0 : 1) : 0.5),
                                    y: extra * size.height / 2)
        setZoomInteraction(zoomed)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        if scale < 1 {
            let showPair = startedAtRest && scale <= 0.8
            let target: CGFloat = showPair ? 0.5 : 1
            if abs(scale - target) > 0.001 {
                let animated = !UIAccessibility.isReduceMotionEnabled
                scrollView.setZoomScale(target, animated: animated)
                if animated { return }
            }
            if showPair { model.showingOverview = true }
        } else if layout.overview && scale >= 1.7 {
            let center = scrollView.convert(CGPoint(x: scrollView.bounds.midX, y: scrollView.bounds.midY), to: book)
            selectPage(at: center.x)
        }
        setZoomInteraction(zoomed)
    }

    /// Show the adjoining face while the fingers are still moving, before committing a new spine.
    private func revealNeighbor() {
        // During a pinch the two leaves align to the edges of the full canvas.
        pages.view.frame = book.bounds
        let pair = layout.asOverview
        let slots = pair.slots(at: model.page)
        let left = slots[0] == model.page
        let leaf = LeafController(slot: slots[left ? 1 : 0], layout: pair, model: model)
        addChild(leaf)
        leaf.view.frame = book.bounds.offsetBy(dx: left ? book.bounds.width : -book.bounds.width, dy: 0)
        book.addSubview(leaf.view)
        leaf.didMove(toParent: self)
        neighbor = leaf
    }

    private func removeNeighbor() {
        guard let neighbor else { return }
        neighbor.willMove(toParent: nil)
        neighbor.view.removeFromSuperview()
        neighbor.removeFromParent()
        self.neighbor = nil
        updatePaperFrame()
    }
}
