import SwiftUI

@MainActor
enum JenkinsLogo {
    static let image: NSImage = {
        guard let url = Bundle.module.url(forResource: "JenkinsLogo", withExtension: "png"),
            let image = NSImage(contentsOf: url)
        else { return NSApp.applicationIconImage }
        image.size = NSSize(width: 20 * image.size.width / image.size.height, height: 20)
        image.isTemplate = false
        image.accessibilityDescription = "Kimo Jenkins"
        return image
    }()
}
