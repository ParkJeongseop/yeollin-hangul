import UIKit
import WebKit

/// 인쇄와 PDF 만들기.
///
/// 웹이 `#yeollin-print-root` 에 `@media print` 전용 쪽 SVG 를 준비한 뒤 요청한다.
/// 인쇄도 먼저 PDF 를 만든 뒤 그 PDF 를 시스템 인쇄에 넘긴다. WebView 인쇄 포매터를 프린터 용지에 바로 맞추면
/// 기본 여백 때문에 한 쪽이 두 장으로 나뉘기 때문이다. PDF 는 문서 쪽 크기 그대로 만들고, 용지 맞춤은 인쇄 시스템이 한다.
@MainActor
enum PrintService {
    struct RenderedPDF {
        let data: Data
        let pageCount: Int
    }

    static func print(pdf: Data, jobName: String) async -> Bool {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        controller.printInfo = info
        controller.printingItem = pdf
        return await withCheckedContinuation { continuation in
            let completion: UIPrintInteractionController.CompletionHandler = { _, completed, _ in
                continuation.resume(returning: completed)
            }
            if UIDevice.current.userInterfaceIdiom == .pad, let view = Presenter.topViewController()?.view {
                let rect = CGRect(x: view.bounds.maxX - 60, y: view.bounds.minY + 44, width: 1, height: 1)
                controller.present(from: rect, in: view, animated: true, completionHandler: completion)
            } else {
                controller.present(animated: true, completionHandler: completion)
            }
        }
    }

    /// 인쇄 포매터를 문서 쪽 크기, 여백 0 으로 PDF 에 그린다.
    static func makePDF(webView: WKWebView, pageWidthMm: Double, pageHeightMm: Double) -> RenderedPDF {
        let points = { (mm: Double) in CGFloat(mm / 25.4 * 72.0) }
        let paper = CGRect(x: 0, y: 0, width: points(pageWidthMm), height: points(pageHeightMm))
        let formatter = webView.viewPrintFormatter()
        formatter.perPageContentInsets = .zero
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        // UIPrintPageRenderer 는 용지 크기를 공개 setter 로 받지 않는다. 널리 쓰이는 KVC 경로로 지정한다.
        renderer.setValue(NSValue(cgRect: paper), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: paper), forKey: "printableRect")

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, paper, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        let bounds = UIGraphicsGetPDFContextBounds()
        for page in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: bounds)
        }
        UIGraphicsEndPDFContext()
        return RenderedPDF(data: data as Data, pageCount: renderer.numberOfPages)
    }
}
