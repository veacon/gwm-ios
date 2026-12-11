import Foundation

struct Session: Codable {
    var deviceId: String
    var phone: String
    var gToken: String
    var gRefreshToken: String
    var ssoId: String
    var beanId: String
    var ssoToken: String
    var ptToken: String
    var btAccessToken: String
    var btRefreshToken: String
    var autoTokenId: String
    var autoUserId: String
    var vin: String
    var carName: String
    var plate: String
}

enum GWMError: LocalizedError {
    case auth(String)
    case api(String)
    case http(Int, String)
    case net(String)

    var errorDescription: String? {
        switch self {
        case .auth(let m): return m
        case .api(let m): return m
        case .http(let code, let m): return "HTTP \(code) \(m)"
        case .net(let m): return m
        }
    }
}
