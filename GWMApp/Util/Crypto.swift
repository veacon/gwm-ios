import Foundation
import CryptoKit
import CommonCrypto

enum Crypto {

    static func sha256Hex(_ text: String) -> String {
        sha256Hex(Data(text.utf8))
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", Int($0)) }.joined()
    }

    static func md5(_ data: Data) -> Data {
        Data(Insecure.MD5.hash(data: data))
    }

    static func randomHex(bytes: Int) -> String {
        var out = ""
        for _ in 0..<bytes {
            out += String(format: "%02x", Int(UInt8.random(in: 0...255)))
        }
        return out
    }

    static func hmacSHA1Base64(key: String, message: String) -> String {
        let symmetric = SymmetricKey(data: Data(key.utf8))
        let mac = HMAC<Insecure.SHA1>.authenticationCode(for: Data(message.utf8), using: symmetric)
        return Data(mac).base64EncodedString()
    }

    // MARK: - AES-256-CBC

    static func aes256CBC(_ data: Data, key: Data, iv: Data, encrypt: Bool) -> Data? {
        let capacity = data.count + kCCBlockSizeAES128
        var out = Data(count: capacity)
        var written = 0
        let operation = encrypt ? CCOperation(kCCEncrypt) : CCOperation(kCCDecrypt)
        let status = out.withUnsafeMutableBytes { outBuf -> Int32 in
            guard let outPtr = outBuf.baseAddress else { return -1 }
            return data.withUnsafeBytes { inBuf in
                key.withUnsafeBytes { keyBuf in
                    iv.withUnsafeBytes { ivBuf in
                        CCCrypt(operation,
                                CCAlgorithm(kCCAlgorithmAES),
                                CCOptions(kCCOptionPKCS7Padding),
                                keyBuf.baseAddress, key.count,
                                ivBuf.baseAddress,
                                inBuf.baseAddress, data.count,
                                outPtr, capacity,
                                &written)
                    }
                }
            }
        }
        guard status == CCCryptorStatus(kCCSuccess) else { return nil }
        return Data(out.prefix(written))
    }

    /// OpenSSL EVP_BytesToKey(MD5) 派生 key/iv
    static func evpDerive(password: String, salt: Data) -> (Data, Data) {
        let pw = Data(password.utf8)
        var derived = Data()
        var prev = Data()
        while derived.count < 48 {
            var input = Data()
            input.append(prev)
            input.append(pw)
            input.append(salt)
            prev = md5(input)
            derived.append(prev)
        }
        let key = derived.subdata(in: 0..<32)
        let iv = derived.subdata(in: 32..<48)
        return (key, iv)
    }

    static func gAEncrypt(_ plaintext: String, keyId: Int = 1) -> String {
        let salt = Data((0..<8).map { _ in UInt8.random(in: 0...255) })
        let (key, iv) = evpDerive(password: C.gAppPassword1, salt: salt)
        guard let cipher = aes256CBC(Data(plaintext.utf8), key: key, iv: iv, encrypt: true) else { return "" }
        var blob = Data("Salted__".utf8)
        blob.append(salt)
        blob.append(cipher)
        return "G_A(\(blob.base64EncodedString()),\(keyId))"
    }

    static func gADecrypt(_ wrapped: String) -> String? {
        guard wrapped.hasPrefix("G_A(") else { return wrapped }
        guard let sep = wrapped.lastIndex(of: ",") else { return nil }
        let b64 = String(wrapped[wrapped.index(wrapped.startIndex, offsetBy: 4)..<sep])
        guard let blob = Data(base64Encoded: b64), blob.count > 16 else { return nil }
        let salt = blob.subdata(in: 8..<16)
        let cipher = blob.subdata(in: 16..<blob.count)
        let (key, iv) = evpDerive(password: C.gAppPassword1, salt: salt)
        guard let plain = aes256CBC(cipher, key: key, iv: iv, encrypt: false) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    // MARK: - 签名

    /// .NET 取余语义（向零取整）
    static func dotnetRem(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return a - q * b
    }

    static func derivedSecret(timestamp: String, deviceId: String, authorization: String) -> String {
        let ts = Int(timestamp) ?? 0
        let index = dotnetRem(dotnetRem(ts, 100000), 32)
        var source = Array(C.secret36)
        if ts % 2 != 0 {
            var transposed: [Character] = []
            transposed.reserveCapacity(36)
            for col in 0..<6 {
                for row in 0..<6 {
                    transposed.append(source[row * 6 + col])
                }
            }
            source = transposed
        }
        let repeated = source + source
        var secretSel = ""
        if index + 6 <= repeated.count {
            secretSel = String(repeated[index..<(index + 6)])
        }
        let offset = dotnetRem(ts, 8)
        let devChars = Array(deviceId)
        var devSel = ""
        if devChars.count >= offset + 6 {
            devSel = String(devChars[offset..<(offset + 6)])
        }
        let authChars = Array(authorization.trimmingCharacters(in: .whitespacesAndNewlines))
        var authSel = ""
        if authChars.count > 9 {
            authSel = String(authChars[3..<9])
        }
        return C.secret32 + secretSel + devSel + authSel
    }

    /// G-App 主签名。headers 的 key 必须是小写。
    static func defaultSign(method: String, url: String, rawBody: String, headers: [String: String]) -> String {
        var canonical = method.uppercased() + url
        let names = ["appid", "authorization", "deviceid", "noteid",
                     "sourceapp", "sourceappver", "sourcetype", "timestamp"]
        for name in names {
            canonical += name + ":" + (headers[name] ?? "")
        }
        if method.lowercased() != "get" {
            canonical += "json=" + rawBody
        }
        canonical += derivedSecret(timestamp: headers["timestamp"] ?? "",
                                   deviceId: headers["deviceid"] ?? "",
                                   authorization: headers["authorization"] ?? "")
        return sha256Hex(canonical)
    }

    /// Java URLEncoder.encode(v, "UTF-8") 等价实现
    static func javaURLEncode(_ text: String) -> String {
        var out = ""
        for byte in text.utf8 {
            if (byte >= 0x30 && byte <= 0x39) ||
               (byte >= 0x41 && byte <= 0x5A) ||
               (byte >= 0x61 && byte <= 0x7A) {
                out.append(Character(UnicodeScalar(byte)))
            } else if byte == 0x2D || byte == 0x5F || byte == 0x2E || byte == 0x2A {
                out.append(Character(UnicodeScalar(byte)))
            } else if byte == 0x20 {
                out.append("+")
            } else {
                out.append(String(format: "%%%02X", Int(byte)))
            }
        }
        return out
    }

    /// BeanTech 签名（path 为不含域名的路径）
    static func beanTechSign(method: String, path: String, nonce: String, timestamp: String, parameter: String) -> String {
        let parts = path.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }
        let decoded = "/" + parts.joined(separator: "/")
        let auth = "bt-auth-appkey:" + C.btAppKey + "bt-auth-nonce:" + nonce + "bt-auth-timestamp:" + timestamp
        var encoded = javaURLEncode(method.uppercased() + decoded + auth + parameter + C.btSecret)
        for token in ["+", "%20", "%0A", "%09", "%0D"] {
            encoded = encoded.replacingOccurrences(of: token, with: "")
        }
        return sha256Hex(encoded)
    }

    /// AutoAI 签名
    static func autoAISign(timestamp: String) -> String {
        let key = "C_KEY=" + C.autoCKey + "&API_KEY=" + C.autoApiKey
        let message = "SIGN_BODY=[]&SIGN_TIME=" + timestamp
        return hmacSHA1Base64(key: key, message: message)
    }

    // MARK: - 签名自检（与参考实现比对）

    static let expectedDefault = "ce0f1a55e62c02e2f1e33eb86ea5dc73bdf794a2affd0f388ae27f90ea980e1f"
    static let expectedBean = "34e4a615d7ea47219bfd1b39c27e1f00ce4f83cf3cba0222e312d69062e5f6ed"
    static let expectedAnonymous = "1c66973ef3e0c3b5f9bcf080876afc979308aad05e75743a9557c8556ebbee73"

    static func selfTest() -> Bool {
        let headers = [
            "appid": "GWM-APP-ANDROID-1100018",
            "authorization": "Bearer abcdefghij",
            "deviceid": "14687e6ab45b46c98cbef63fd9c2155",
            "noteid": "145765423214576567716671",
            "sourceapp": "GWM",
            "sourceappver": "2.1.5",
            "sourcetype": "ANDROID",
            "timestamp": "1796962594000"
        ]
        let sign = defaultSign(method: "POST",
                               url: "https://gapp-api.gwmapp-h.com/gcar/v1/app/android/vehicle/query-vehicle-list",
                               rawBody: "{\"vehicleVersion\":13}",
                               headers: headers)
        let bean = beanTechSign(method: "POST",
                                path: "/app-api/api/v1.0/vehicle/T5/sendCmd",
                                nonce: "9f2c1d4e6a8b0c2d4e6f8a0b2c4d6e8f",
                                timestamp: "1796962594000",
                                parameter: "json={\"a\":1}")
        var anonymousHeaders = headers
        anonymousHeaders["authorization"] = ""
        let anonymous = defaultSign(method: "POST",
                                    url: "https://gapp-api.gwmapp-h.com/api-guser/v5/token/refresh",
                                    rawBody: "",
                                    headers: anonymousHeaders)
        return sign == expectedDefault && bean == expectedBean && anonymous == expectedAnonymous
    }
}
