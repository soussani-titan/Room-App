import SDExport
import UIKit

/// Turns pages into files and pictures. Safe to use away from the main thread.
public enum PageRenderer {
    /// Writes one page at a time straight to disk, so length costs no memory.
    public static func writePDF(
        _ pages: [Page], title: String, to url: URL, onPage: (Int) throws -> Void = { _ in }
    ) throws {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "SpaceDraft",
        ]
        var failure: (any Error)?
        try UIGraphicsPDFRenderer(bounds: bounds(pages.first), format: format).writePDF(to: url) { context in
            for (index, page) in pages.enumerated() {
                do { try onPage(index) } catch {
                    failure = error
                    return
                }
                autoreleasepool {
                    context.beginPage(withBounds: bounds(page), pageInfo: [:])
                    PagePainter(page: page).draw(in: context.cgContext)
                }
            }
        }
        if let failure {
            try? FileManager.default.removeItem(at: url)
            throw failure
        }
    }

    /// - Parameter side: the longer side in pixels.
    public static func picture(of page: Page, side: Int) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = CGFloat(side) / max(page.size.x, page.size.y)
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(bounds: bounds(page), format: format).image { context in
            UIColor.white.setFill()
            context.fill(bounds(page))
            PagePainter(page: page).draw(in: context.cgContext)
        }
    }

    private static func bounds(_ page: Page?) -> CGRect {
        CGRect(x: 0, y: 0, width: page?.size.x ?? 595, height: page?.size.y ?? 842)
    }
}
