import SwiftUI

/// A separate image view lets the transition move the logo independently of the panel.
struct MenuLogo: NSViewRepresentable {
    let imageView = NSImageView(image: JenkinsLogo.image)

    func makeNSView(context: Context) -> NSImageView {
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.setAccessibilityElement(false)
        return imageView
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {}
}
