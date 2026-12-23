import SwiftUI

extension View {
    /// Sideways drag that leaves vertical drags to the enclosing ScrollView.
    ///
    /// From iOS 18 a SwiftUI `DragGesture` on a row claims the touch in every direction, so the list
    /// can't be scrolled by dragging on a card. A UIKit pan that refuses to begin on vertical movement
    /// doesn't have that problem. iOS 17 and macOS keep the SwiftUI gesture, which works there.
    @ViewBuilder
    func horizontalPan(onChanged: @escaping (CGFloat) -> Void,
                       onEnded: @escaping (CGFloat) -> Void) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) {
            gesture(HorizontalPanRecognizer(onChanged: onChanged, onEnded: onEnded))
        } else {
            modifier(HorizontalDragFallback(onChanged: onChanged, onEnded: onEnded))
        }
        #else
        modifier(HorizontalDragFallback(onChanged: onChanged, onEnded: onEnded))
        #endif
    }
}

private struct HorizontalDragFallback: ViewModifier {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void
    @State private var isHorizontal: Bool?

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { v in
                    if isHorizontal == nil {
                        isHorizontal = abs(v.translation.width) > abs(v.translation.height)
                    }
                    if isHorizontal == true { onChanged(v.translation.width) }
                }
                .onEnded { v in
                    if isHorizontal == true { onEnded(v.translation.width) }
                    isHorizontal = nil
                }
        )
    }
}

#if os(iOS)
@available(iOS 18.0, *)
private struct HorizontalPanRecognizer: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = pan.translation(in: pan.view).x
        switch pan.state {
        case .began, .changed: onChanged(x)
        case .ended, .cancelled, .failed: onEnded(x)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }
    }
}
#endif
