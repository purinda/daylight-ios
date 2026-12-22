import AVFoundation
import SwiftUI
import UIKit

/// The Mac's picture on the desktop screen (section 4.4): each picture as
/// soon as it is decoded, whole and never stretched, with black around it
/// where the screen and the picture differ in shape. `PictureFit` tells
/// where in this view the picture is.
///
/// It shows `pictures` while it is on screen. When it goes, the picture
/// comes off the screen with it.
struct DesktopPictureView: UIViewRepresentable {
    let pictures: any DesktopPictures
    /// The name of the Mac whose desktop this is, for VoiceOver.
    let macName: String

    func makeUIView(context: Context) -> PictureHostView {
        PictureHostView()
    }

    func updateUIView(_ view: PictureHostView, context: Context) {
        view.accessibilityLabel = String(localized: "Desktop of \(macName)")
        view.pictures = pictures
    }

    static func dismantleUIView(_ view: PictureHostView, coordinator: ()) {
        view.pictures = nil
    }
}

/// The black space a desktop's picture shows in. It holds a layer that
/// draws the pictures for as long as it has pictures to show and is in a
/// window, and no longer: when either ends the layer leaves the screen at
/// once, so a picture never stays up after its desktop has gone.
final class PictureHostView: UIView {
    /// The pictures to show, the newest at once. Nil shows none.
    var pictures: (any DesktopPictures)? {
        didSet { showOrStop() }
    }

    /// The pictures on show, the view that draws them and what gives it
    /// each one.
    private var showing: (pictures: any DesktopPictures, view: PictureLayerView, feed: PictureFeed)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isAccessibilityElement = true
        accessibilityTraits = .image
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("This view is made in code.")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        showOrStop()
    }

    private func showOrStop() {
        let wanted = window == nil ? nil : pictures
        guard wanted !== showing?.pictures else { return }
        if let showing {
            // The pictures stop coming first, so that none arrives after
            // the last has gone.
            showing.pictures.show(nil)
            showing.view.removeFromSuperview()
            showing.feed.stop()
        }
        showing = nil
        guard let wanted else { return }

        // A new layer for each desktop: it starts with no picture, and has
        // nothing left of the desktop before.
        let view = PictureLayerView(frame: bounds)
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(view)
        let feed = PictureFeed(renderer: view.displayLayer.sampleBufferRenderer)
        showing = (wanted, view, feed)
        wanted.show { feed.show($0) }
    }
}

/// A view whose layer draws pictures, each fitted whole in the view's
/// bounds as `PictureFit` fits it. Being the view's own layer, it keeps
/// that fit while the view turns, changes size or shrinks above the
/// keyboard.
final class PictureLayerView: UIView {
    override static var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }

    var displayLayer: AVSampleBufferDisplayLayer {
        // The view's layer is of the class it asks for above.
        layer as! AVSampleBufferDisplayLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        displayLayer.videoGravity = .resizeAspect
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("This view is made in code.")
    }
}
