import SwiftUI

struct CurlReader: UIViewControllerRepresentable {
    let model: ReaderModel
    let layout: BookLayout
    let page: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> BookZoomController {
        let spine: UIPageViewController.SpineLocation = layout.spread ? .mid : layout.rightBound ? .max : .min
        let controller = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                              options: [.spineLocation: spine.rawValue])
        let coordinator = context.coordinator
        let host = BookZoomController(pages: controller, layout: layout, model: model)
        coordinator.host = host
        controller.isDoubleSided = layout.spread
        controller.delegate = coordinator
        controller.view.backgroundColor = .black
        controller.view.semanticContentAttribute = .forceLeftToRight
        coordinator.display(page, animated: false)
        // Keep page turns interactive even with Reduce Motion enabled.
        controller.dataSource = coordinator
        for gesture in controller.gestureRecognizers {
            if gesture is UITapGestureRecognizer {
                gesture.isEnabled = false
                continue
            }
            (gesture as? UIPanGestureRecognizer)?.maximumNumberOfTouches = 1
            // Let UIKit track drags across the entire viewport without enlarging the paper.
            host.view.addGestureRecognizer(gesture)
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
            guard let controller, let target = layout.visible(at: page).first else { return }
            guard !turning else {
                deferred = target == active ? nil : target
                return
            }
            guard active != target else { return }
            let old = active ?? target
            let direction: UIPageViewController.NavigationDirection = (target > old) == layout.rightBound ? .reverse : .forward
            let curl = animated && !zoomed && abs(target - old) <= (layout.spread ? 2 : 1)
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
                // A second edge tap can arrive before UIKit finishes the first curl.
                display(deferred, animated: true)
            }
        }

        private func isCenter(_ point: CGPoint, in bounds: CGRect) -> Bool {
            // Measure the outer 20% on each side of the paper, excluding the margins.
            bounds.contains(point) && (0.20...0.80).contains((point.x - bounds.minX) / bounds.width)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard !(touch.view is UIControl) else { return false }
            guard let tap = gestureRecognizer as? UITapGestureRecognizer, tap.numberOfTapsRequired == 2 else {
                return true
            }
            // Reject edge touches before the double tap recognizer can delay a page turn.
            guard let view = zoomed ? host?.view : controller?.view else { return false }
            return isCenter(touch.location(in: view), in: view.bounds)
        }

        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard let host, let view = controller?.view else { return }
            let location = tap.location(in: view)
            let bounds = view.bounds
            let inside = bounds.contains(location)
            // Side margins extend the tap zones. In overview, tapping artwork selects a page.
            if !zoomed, (bounds.minY..<bounds.maxY).contains(location.y),
               !(reader.layout.overview && inside), !isCenter(location, in: bounds) {
                turn(left: location.x < bounds.midX)
                return
            }
            guard !turning else { return }
            if !zoomed, reader.layout.overview, inside,
               leaves.contains(where: { $0.containsArtwork(at: tap.location(in: $0.view)) }) {
                host.selectPage(at: tap.location(in: host.view).x)
            } else {
                reader.model.controls.toggle()
            }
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
                display(next, animated: true)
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
