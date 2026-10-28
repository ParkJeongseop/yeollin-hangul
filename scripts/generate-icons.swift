// 임시 앱 아이콘 생성기: 남색 바탕에 흰 "열" 글자.
// 사용: swift scripts/generate-icons.swift <출력 PNG 경로> <크기px> [round]
import AppKit
import CoreText

let args = CommandLine.arguments
guard args.count >= 3, let size = Int(args[2]) else {
    FileHandle.standardError.write("usage: generate-icons.swift <out.png> <size> [round]\n".data(using: .utf8)!)
    exit(2)
}
let output = URL(fileURLWithPath: args[1])
let round = args.count > 3 && args[3] == "round"
let side = CGFloat(size)

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: (round ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)!
let rect = CGRect(x: 0, y: 0, width: side, height: side)
let navy = CGColor(red: 0.12, green: 0.29, blue: 0.55, alpha: 1)
let sky = CGColor(red: 0.20, green: 0.47, blue: 0.80, alpha: 1)
if round {
    context.addEllipse(in: rect)
    context.clip()
}
let gradient = CGGradient(colorsSpace: space, colors: [sky, navy] as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: side), end: CGPoint(x: side, y: 0), options: [])

let font = NSFont.systemFont(ofSize: side * 0.56, weight: .heavy)
let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
let line = CTLineCreateWithAttributedString(NSAttributedString(string: "열", attributes: attributes))
let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
context.textPosition = CGPoint(x: (side - bounds.width) / 2 - bounds.minX, y: (side - bounds.height) / 2 - bounds.minY)
CTLineDraw(line, context)

let image = context.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
try! rep.representation(using: .png, properties: [:])!.write(to: output)
