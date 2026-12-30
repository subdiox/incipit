import UIKit

/// One physical face, including the blank inside covers. Keep the bitmap
/// aligned to the binding so continuous artwork meets at the gutter.
final class LeafController: UIViewController {
    let slot: Int
    private let layout: BookLayout
    private let model: ReaderModel
    private let artwork = UIImageView()
    private let crease = CAGradientLayer()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let retry = UIButton(type: .system)
    private var loading: Task<Void, Never>?
    private var overviewProgress: CGFloat = 0
    private var isLeft: Bool { layout.slots(at: slot).first == slot }
    var imageSize: CGSize? { artwork.image?.size }
    var onImageReady: (() -> Void)?

    init(slot: Int, layout: BookLayout, model: ReaderModel) {
        self.slot = slot
        self.layout = layout
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit { loading?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard (0..<layout.count).contains(slot) else {
            addEndpaper()
            return
        }
        view.clipsToBounds = true
        view.addSubview(artwork)
        artwork.isAccessibilityElement = true
        artwork.accessibilityLabel = L10n.format("reader.pageLabel", (slot + 1).formatted())
        artwork.accessibilityIdentifier = "page-\(slot)"
        spinner.color = .white
        spinner.hidesWhenStopped = true
        view.addSubview(spinner)
        retry.configuration = .tinted()
        retry.configuration?.title = String(localized: "common.reload")
        retry.configuration?.image = UIImage(systemName: "arrow.clockwise")
        retry.configuration?.imagePadding = 6
        retry.tintColor = .white
        retry.addTarget(self, action: #selector(loadPage), for: .touchUpInside)
        retry.isHidden = true
        view.addSubview(retry)
        if layout.spread {
            crease.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.04).cgColor,
                             UIColor.black.withAlphaComponent(0.18).cgColor]
            crease.startPoint = CGPoint(x: isLeft ? 0 : 1, y: 0.5)
            crease.endPoint = CGPoint(x: isLeft ? 1 : 0, y: 0.5)
            view.layer.addSublayer(crease)
        }
        loadPage()
    }

    @objc private func loadPage() {
        retry.isHidden = true
        if let image = model.images.cached(model.book, page: slot) {
            display(image)
            return
        }
        spinner.startAnimating()
        loading = Task { [weak self, model, slot] in
            do {
                let image = try await model.images.image(model.book, page: slot)
                self?.display(image)
            } catch {
                self?.spinner.stopAnimating()
                self?.retry.isHidden = false
            }
        }
    }

    private func display(_ image: UIImage) {
        spinner.stopAnimating()
        artwork.image = image
        view.setNeedsLayout()
        onImageReady?()
    }

    func containsArtwork(at point: CGPoint) -> Bool {
        view.bounds.contains(point) && artwork.frame.contains(point)
    }

    func setOverviewProgress(_ progress: CGFloat) {
        guard !layout.spread, overviewProgress != progress else { return }
        overviewProgress = progress
        view.setNeedsLayout()
    }

    private func addEndpaper() {
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = UIColor(white: 0.95, alpha: 1)
        label.font = .preferredFont(forTextStyle: .title2)
        label.adjustsFontForContentSizeCategory = true
        label.text = slot < 0 ? model.book.title : String(localized: "reading.finished")
        let hint = UILabel()
        hint.textAlignment = .center
        hint.numberOfLines = 0
        hint.font = .preferredFont(forTextStyle: .subheadline)
        hint.adjustsFontForContentSizeCategory = true
        hint.textColor = UIColor(white: 0.72, alpha: 1)
        hint.text = slot < 0 ? (layout.rightBound ? String(localized: "reader.tapLeft") : String(localized: "reader.tapRight")) : model.book.title
        let stack = UIStackView(arrangedSubviews: [label, hint])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.8),
            stack.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor, multiplier: 0.9)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = view.bounds
        guard bounds.size != .zero else { return }
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
        let retrySize = retry.sizeThatFits(bounds.size)
        retry.bounds.size = CGSize(width: min(bounds.width, max(148, retrySize.width)),
                                   height: max(50, retrySize.height))
        retry.center = spinner.center
        guard let image = artwork.image else { return }
        let size = layout.artworkSize(image.size, in: bounds.size)
        let origin = layout.artworkOrigin(size, in: bounds.size, slot: slot)
        var frame = CGRect(origin: origin, size: size)
        // Ease the single-page crop back to the complete page as the other leaf appears.
        if overviewProgress > 0 {
            let pair = layout.asOverview
            let fitted = pair.artworkSize(image.size, in: bounds.size)
            let aligned = pair.artworkOrigin(fitted, in: bounds.size, slot: slot)
            frame.origin.x += (aligned.x - origin.x) * overviewProgress
            frame.origin.y += (aligned.y - origin.y) * overviewProgress
            frame.size.width += (fitted.width - size.width) * overviewProgress
            frame.size.height += (fitted.height - size.height) * overviewProgress
        }
        artwork.frame = frame
        crease.frame = CGRect(x: isLeft ? bounds.width - 14 : 0, y: artwork.frame.minY,
                              width: 14, height: artwork.frame.height)
    }
}
