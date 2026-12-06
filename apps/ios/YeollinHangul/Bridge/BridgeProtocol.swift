import Foundation

/// 웹 ↔ 네이티브 브리지 계약 (protocol v1).
/// 정본은 `apps/web/src/bridge/protocol.ts` 이고 필드 이름은 그대로 맞춘다. 설명은 docs/BRIDGE.md.
enum BridgeProtocol {
    static let version = 1
    /// `window.webkit.messageHandlers.<name>` — 웹의 `IOS_HANDLER_NAME` 과 같아야 한다.
    static let iosHandlerName = "yeollin"
    static let scheme = "yeollin"
    static let host = "app"
    static let documentPathPrefix = "/__document/"
}

/// 웹에서 온 메시지의 머리. params 는 메서드별 타입으로 다시 디코딩한다.
struct InboundHeader: Decodable {
    let v: Int
    let kind: String
    let id: Int?
    let method: String
}

struct InboundParams<P: Decodable>: Decodable {
    let params: P
}

struct ContentLossSummary: Codable {
    let count: Int
    let notice: String?
}

struct ReadyParams: Decodable {
    let `protocol`: Int
    let studioVersion: String
    let webVersion: String
}

struct SaveParams: Decodable {
    let mode: String
    let format: String
    let fileName: String
    let data: String
    let contentLoss: ContentLossSummary
    let dropsPassword: Bool
}

struct ShareParams: Decodable {
    let format: String
    let fileName: String
    let data: String
    let contentLoss: ContentLossSummary
}

struct PrintParams: Decodable {
    let jobName: String?
    let fileName: String?
    let pageCount: Int
    let pageWidthMm: Double
    let pageHeightMm: Double
}

struct PickImageParams: Decodable {
    let purpose: String
}

struct PickImageResult: Encodable {
    let name: String
    let mimeType: String
    let data: String
}

struct StateParams: Decodable {
    let dirty: Bool
    let hasDocument: Bool
    let pageCount: Int
    let fileName: String
    let sourceFormat: String
}

struct ThumbnailParams: Decodable {
    let mimeType: String
    let data: String
}

struct LogParams: Decodable {
    let level: String
    let message: String
}

struct ReadyResult: Encodable {
    let platform = "ios"
    let appVersion: String
}

struct SaveResult: Encodable {
    let saved: Bool
    let fileName: String?
    let canSaveInPlace: Bool?
}

struct CompletedResult: Encodable {
    let completed: Bool
}

struct EmptyPayload: Encodable {}

struct OpenedPayload: Encodable {
    let fileName: String
    let canSaveInPlace: Bool
}

struct CommandPayload: Encodable {
    let id: String
}

/// 네이티브 툴바가 웹에 요청하는 명령. 웹 `NativeCommandId` 와 같은 값.
enum NativeCommand: String {
    case save
    case saveAs
    case saveAsHwp
    case saveAsHwpx
    case share
    case print
    case exportPdf
}

enum BridgeError: Error {
    case cancelled
    case failed(String)

    var code: String {
        switch self {
        case .cancelled: return "cancelled"
        case .failed: return "failed"
        }
    }

    var message: String {
        switch self {
        case .cancelled: return "사용자가 취소했습니다."
        case .failed(let message): return message
        }
    }
}

private struct ResponseOK<R: Encodable>: Encodable {
    let v = BridgeProtocol.version
    let kind = "response"
    let id: Int
    let ok = true
    let result: R
}

private struct ResponseError: Encodable {
    struct Body: Encodable {
        let code: String
        let message: String
    }

    let v = BridgeProtocol.version
    let kind = "response"
    let id: Int
    let ok = false
    let error: Body
}

private struct EventEnvelope<P: Encodable>: Encodable {
    let v = BridgeProtocol.version
    let kind = "event"
    let event: String
    let payload: P
}

enum BridgeEncoder {
    static func response<R: Encodable>(id: Int, result: R) -> String {
        encode(ResponseOK(id: id, result: result))
    }

    static func error(id: Int, _ error: BridgeError) -> String {
        encode(ResponseError(id: id, error: .init(code: error.code, message: error.message)))
    }

    static func event<P: Encodable>(_ name: String, payload: P) -> String {
        encode(EventEnvelope(event: name, payload: payload))
    }

    private static func encode<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(value), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}
