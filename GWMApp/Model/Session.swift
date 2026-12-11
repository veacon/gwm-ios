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

    enum CodingKeys: String, CodingKey {
        case deviceId, phone, gToken, gRefreshToken, ssoId, beanId
        case ssoToken, ptToken, btAccessToken, btRefreshToken
        case autoTokenId, autoUserId, vin, carName, plate
    }

    init(deviceId: String, phone: String, gToken: String, gRefreshToken: String,
         ssoId: String, beanId: String, ssoToken: String, ptToken: String,
         btAccessToken: String, btRefreshToken: String, autoTokenId: String,
         autoUserId: String, vin: String, carName: String, plate: String) {
        self.deviceId = deviceId
        self.phone = phone
        self.gToken = gToken
        self.gRefreshToken = gRefreshToken
        self.ssoId = ssoId
        self.beanId = beanId
        self.ssoToken = ssoToken
        self.ptToken = ptToken
        self.btAccessToken = btAccessToken
        self.btRefreshToken = btRefreshToken
        self.autoTokenId = autoTokenId
        self.autoUserId = autoUserId
        self.vin = vin
        self.carName = carName
        self.plate = plate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value(_ key: CodingKeys) -> String {
            let raw = try? c.decodeIfPresent(String.self, forKey: key)
            return raw.flatMap { $0 } ?? ""
        }
        deviceId = value(.deviceId)
        phone = value(.phone)
        gToken = value(.gToken)
        gRefreshToken = value(.gRefreshToken)
        ssoId = value(.ssoId)
        beanId = value(.beanId)
        ssoToken = value(.ssoToken)
        ptToken = value(.ptToken)
        btAccessToken = value(.btAccessToken)
        btRefreshToken = value(.btRefreshToken)
        autoTokenId = value(.autoTokenId)
        autoUserId = value(.autoUserId)
        vin = value(.vin)
        carName = value(.carName)
        plate = value(.plate)
    }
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
