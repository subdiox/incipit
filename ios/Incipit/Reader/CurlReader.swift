import SwiftUI

struct CurlReader: UIViewControllerRepresentable {
    let model: ReaderModel
    let layout: BookLayout
    let page: Int
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> BookZoomController {
        let spine: UIPageViewController.SpineLocation = layout.spread ? .mid : layout.rightBound ? .max : .min
        let controller = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                              options: [.spineLocation: spine.rawValue])
        let coordinator = context.coordinator
        let host = BookZoomController(pages: controller, layout: layout, model: model, reduceMotion: reduceMotion)
        coordinator.host = host
        controller.isDoubleSided = layout.spread
        controller.delegate = coordinator
        controller.view.backgroundColor = .black
        controller.view.semanticContentAttribute = .forceLeftToRight
        coordinator.display(page, animated: false)
        if !reduceMotion {
            controller.dataSource = coordinator
            for gesture in controller.gestureRecognizers {
                if gesture is UITapGestureRecognizer { gesture.isEnabled = false }
                (gesture as? UIPanGestureRecognizer)?.maximumNumberOfTouches = 1
            }
        } else {
            for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
                let swipe = UISwipeGestureRecognizer(target: coordinator, action: #selector(Coordinator.swiped))
                swipe.direction = direction
                controller.view.addGestureRecognizer(swipe)
            }
        }
        coordinator.installTaps(on: host.view)
        return host
    }

    func updateUIViewController(_ controller: BookZoomController, context: Context) {
        context.coordinator.display(page, animated: true)
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIGestureRecognizerDelegate {
        weak var host: BookZoomController?
        private var controller: UIPageViewController? { host?.pages }
        private let reader: CurlReader
        private var turning = false {
            didSet { host?.turning = turning }
        }
        private var active: Int?
        private var deferred: Int?

        init(_ reader: CurlReader) { self.reader = reader }

        private var leaves: [LeafController] { controller?.viewControllers as? [LeafController] ?? [] }
        private var zoomed: Bool { host?.zoomed == true }

        private func makeLeaf(_ slot: Int) -> LeafController {
            let leaf = LeafController(slot: slot, layout: reader.layout, model: reader.model)
            leaf.onImageReady = { [weak host] in host?.viewIfLoaded?.setNeedsLayout() }
            return leaf
        }

        func installTaps(on view: UIView) {
            let single = UITapGestureRecognizer(target: self, action: #selector(Coordinator.tapped))
            let double = UITapGestureRecognizer(target: self, action: #selector(Coordinator.zoom))
            double.numberOfTapsRequired = 2
            single.delegate = self
            double.delegate = self
            single.require(toFail: double)
            view.addGestureRecognizer(single)
            view.addGestureRecognizer(double)
        }

        func display(_ page: Int, animated: Bool) {
            let layout = reader.layout
            guard let controller, let target = layout.visible(at: page).first, active != target else { return }
            guard !turning else {
                deferred = target
                return
            }
            let old = active ?? target
            let direction: UIPageViewController.NavigationDirection = (target > old) == layout.rightBound ? .reverse : .forward
            let curl = animated && !reader.reduceMotion && !zoomed && abs(target - old) <= (layout.spread ? 2 : 1)
            host?.resetZoom()
            active = target
            turning = curl
            controller.setViewControllers(layout.slots(at: page).map(makeLeaf),
                                          direction: direction, animated: curl) { [weak self] _ in
                guard let self else { return }
                turning = false
                applyDeferred()
            }
        }

        private func applyDeferred() {
            if let deferred {
                self.deferred = nil
                display(deferred, animated: false)
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            return !(touch.view is UIControl)
        }

        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard let host, let view = controller?.view, !turning else { return }
            let location = tap.location(in: view)
            guard view.bounds.contains(location) else {
                reader.model.controls.toggle()
                return
            }
            if reader.layout.overview && !zoomed {
                if leaves.contains(where: { $0.containsArtwork(at: tap.location(in: $0.view)) }) {
                    host.selectPage(at: tap.location(in: host.view).x)
                } else {
                    reader.model.controls.toggle()
                }
                return
            }
            let fraction = location.x / view.bounds.width
            if zoomed || (0.32...0.68).contains(fraction) {
                reader.model.controls.toggle()
            } else {
                turn(left: fraction < 0.5)
            }
        }

        @objc func swiped(_ swipe: UISwipeGestureRecognizer) {
            if !zoomed { turn(left: swipe.direction == .right) }
        }

        @objc func zoom(_ tap: UITapGestureRecognizer) {
            guard !turning, let view = controller?.view, zoomed || view.bounds.contains(tap.location(in: view)) else { return }
            host?.toggleZoom(at: tap)
        }

        private func turn(left: Bool) {
            let model = reader.model
            if let next = reader.layout.destination(from: model.page, forward: left == reader.layout.rightBound) {
                model.controls = false
                model.page = next
            } else {
                model.controls = true
            }
        }

        private func adjacent(_ controller: UIViewController, before: Bool) -> UIViewController? {
            guard let leaf = controller as? LeafController,
                  let slot = reader.layout.neighbor(of: leaf.slot, before: before) else { return nil }
            return makeLeaf(slot)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerBefore viewController: UIViewController) -> UIViewController? {
            adjacent(viewController, before: true)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerAfter viewController: UIViewController) -> UIViewController? {
            adjacent(viewController, before: false)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                willTransitionTo pendingViewControllers: [UIViewController]) {
            turning = true
        }

        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            turning = false
            // Do not change the anchor on a cancelled interactive curl.
            if completed, let page = leaves.map(\.slot).filter({ (0..<reader.layout.count).contains($0) }).min() {
                active = page
                if deferred == nil { reader.model.page = page }
                reader.model.controls = false
            }
            applyDeferred()
        }
    }
}
