import Foundation
import Combine

struct VehicleControl: Identifiable {
    let id = UUID()
    let title: String
    let type: String
    let body: J?
    let symbol: String
    var timely: Bool = false
}

@MainActor
final class GwmAPI: ObservableObject {

    @Published var session: Session?
    @Published var status: VehicleStatus?
    @Published var busy = false
    @Published var toast = ""
    @Published var errorText = ""

    private let storeKey = "gwm.session.v1"
    private var deviceId: String

    init() {
        if let data = UserDefaults.standard.data(forKey: "gwm.session.v1"),
           let saved = try? JSONDecoder().decode(Session.self, from: data) {
            session = saved
            deviceId = saved.deviceId
        } else {
            deviceId = Crypto.randomHex(bytes: 16)
        }
    }

    var isLoggedIn: Bool { session != nil }

    func logout() {
        session = nil
        status = nil
        toast = ""
        errorText = ""
        UserDefaults.standard.removeObject(forKey: storeKey)
    }

    // MARK: - 登录

    func sendSms(phone: String) async throws {
        let payload = dotNetJSON(.obj([
            ("phone", .s(phone)),
            ("flag", .s("LOGIN"))
        ]))
        let body = Crypto.gAEncrypt(payload)
        _ = try await gAppPost(path: C.pathSmsSend, body: body, token: nil)
    }

    func login(phone: String, code: String) async throws {
        busy = true
        defer { busy = false }
        let payload = dotNetJSON(.obj([
            ("code", .s(code)),
            ("phone", .s(phone)),
            ("deviceToken", .s(""))
        ]))
        let body = Crypto.gAEncrypt(payload)
        let data = try await gAppPost(path: C.pathSmsLogin, body: body, token: nil)
        guard let dict = VehicleStatus.lowerAll(data) as? [String: Any] else {
            throw GWMError.api("登录响应格式异常")
        }
        guard let gToken = text(dict["gtoken"]) ?? text(dict["token"]),
              let userId = text(dict["userid"]) else {
            throw GWMError.api("登录响应缺少必要字段")
        }
        var newSession = Session(
            deviceId: deviceId,
            phone: phone,
            gToken: gToken,
            gRefreshToken: text(dict["grefreshtoken"]) ?? text(dict["refreshtoken"]) ?? "",
            ssoId: userId,
            beanId: text(dict["beanid"]) ?? "",
            ssoToken: text(dict["ssotoken"]) ?? "",
            ptToken: text(dict["pttoken"]) ?? "",
            btAccessToken: "",
            btRefreshToken: "",
            autoTokenId: "",
            autoUserId: "",
            vin: "",
            carName: "",
            plate: ""
        )
        session = newSession
        persist()

        try await beanLogin()
        try await autoLogin()
        try await loadVehicles()

        if let current = session { newSession = current }
        persist()
        try await fetchStatus()
        errorText = ""
    }

    func refreshSession() async throws {
        guard session != nil else { return }
        let data = try await gAppPost(path: C.pathRefresh, body: "", token: session?.btAccessToken)
        if let dict = VehicleStatus.lowerAll(data) as? [String: Any] {
            if let token = text(dict["gtoken"]) ?? text(dict["token"]) { session?.gToken = token }
            if let sso = text(dict["ssotoken"]) { session?.ssoToken = sso }
            if let pt = text(dict["pttoken"]) { session?.ptToken = pt }
        }
        persist()
        try await beanLogin()
        try await autoLogin()
    }

    /// 导入官方 App 的登录态（不产生新的设备登录事件）
    func applyImported(_ json: String) async throws {
        busy = true
        defer { busy = false }
        guard let data = json.data(using: .utf8),
              let imported = try? JSONDecoder().decode(Session.self, from: data),
              !imported.deviceId.isEmpty else {
            throw GWMError.api("会话文本格式不正确：缺少 deviceId")
        }
        session = imported
        deviceId = imported.deviceId
        persist()
        if imported.vin.isEmpty {
            try await loadVehicles()
        }
        try await fetchStatus()
        errorText = ""
    }

    private func beanLogin() async throws {
        guard let current = session else { throw GWMError.auth("未登录") }
        let ssoToken = current.ssoToken.isEmpty ? current.ptToken : current.ssoToken
        let body = dotNetJSON(.obj([
            ("appType", .i(0)),
            ("deviceId", .s(current.deviceId)),
            ("phone", .s(current.phone)),
            ("ssoId", .s(current.ssoId)),
            ("ssoToken", .s(ssoToken))
        ]))
        var extra: [String: String] = [:]
        if !current.beanId.isEmpty { extra["beanId"] = current.beanId }
        let data = try await btRequest(method: "POST", path: C.pathBtLogin, body: body,
                                       parameter: "json=" + body, query: "",
                                       vin: "", extra: extra)
        guard let dict = VehicleStatus.lowerAll(data) as? [String: Any],
              let token = text(dict["accesstoken"]) else {
            throw GWMError.api("BeanTech 登录失败")
        }
        session?.btAccessToken = token
        if let refresh = text(dict["refreshtoken"]) { session?.btRefreshToken = refresh }
        if let bean = text(dict["beanid"]), !bean.isEmpty { session?.beanId = bean }
        persist()
    }

    private func autoLogin() async throws {
        guard let current = session else { throw GWMError.auth("未登录") }
        let payload = dotNetJSON(.obj([
            ("body", .obj([
                ("appType", .i(0)),
                ("phone", .s(current.phone)),
                ("pushId", .s("0")),
                ("pushKey", .s("0")),
                ("ssoid", .s(current.ssoId)),
                ("ssoTk", .s(current.ssoToken))
            ])),
            ("header", .obj([
                ("brandType", .s("gwm")),
                ("cVer", .s(C.sourceAppVer)),
                ("fn", .s("GW.M.APP_LOGIN")),
                ("fv", .s("0202")),
                ("mobileId", .s(current.deviceId)),
                ("osType", .s("Android")),
                ("osVer", .s("")),
                ("rs", .s("2")),
                ("ts", .s(GwmAPI.chinaTimestamp())),
                ("tk", .s("")),
                ("v", .s("1.0"))
            ]))
        ]))
        guard let encoded = payload.addingPercentEncoding(withAllowedCharacters: GwmAPI.unreserved) else {
            throw GWMError.api("参数编码失败")
        }
        let milliseconds = GwmAPI.nowMs()
        let url = C.gAppBase + C.pathAutoLogin + "?p=" + encoded
        var headers: [String: String] = [
            "v": "1.0",
            "cid": current.deviceId,
            "client": "phone",
            "sign": Crypto.autoAISign(timestamp: milliseconds),
            "time": milliseconds,
            "ckey": C.autoCKey,
            "protocolVer": "2.1.2",
            "brandType": "GWM",
            "Accept-Encoding": "gzip",
            "User-Agent": C.userAgent
        ]
        if !current.autoTokenId.isEmpty { headers["token"] = current.autoTokenId }
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = "GET"
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let data = try await perform(request)
        guard let dict = VehicleStatus.lowerAll(data) as? [String: Any],
              let tokenId = text(dict["tokenid"]) else {
            throw GWMError.api("AutoAI 登录失败")
        }
        session?.autoTokenId = tokenId
        if let uid = text(dict["userid"]) { session?.autoUserId = uid }
        persist()
    }

    private func loadVehicles() async throws {
        let body = dotNetJSON(.obj([("vehicleVersion", .i(13))]))
        let data = try await gAppPost(path: C.pathVehicles, body: body, token: session?.btAccessToken)
        guard let dict = VehicleStatus.lowerAll(data) as? [String: Any] else {
            throw GWMError.api("车辆列表异常")
        }
        let list = (dict["acquirevehicleslist"] as? [Any])
            ?? (dict["vehicles"] as? [Any])
            ?? []
        guard let first = list.first as? [String: Any],
              let vin = text(first["vin"]) else {
            throw GWMError.api("该账号下没有可用车辆")
        }
        session?.vin = vin
        session?.carName = text(first["modelname"])
            ?? text(first["commonmodelname"])
            ?? text(first["showbrandname"])
            ?? "我的长城"
        session?.plate = text(first["licensenumber"]) ?? ""
        persist()
    }

    // MARK: - 车况

    func fetchStatus() async throws {
        guard let current = session, !current.vin.isEmpty else {
            throw GWMError.auth("请先登录")
        }
        let data = try await btRequest(method: "GET", path: C.pathBtStatus, body: nil,
                                       parameter: "vin=" + current.vin,
                                       query: "?vin=" + current.vin, vin: current.vin)
        guard let dict = data as? [String: Any] else {
            throw GWMError.api("车况数据为空")
        }
        status = VehicleStatus(dict: dict)
    }

    func reload() async {
        busy = true
        defer { busy = false }
        do {
            try await fetchStatus()
            errorText = ""
        } catch {
            let firstError = error
            do {
                try await refreshSession()
                try await fetchStatus()
                errorText = ""
            } catch {
                errorText = firstError.localizedDescription
            }
        }
    }

    // MARK: - 远控

    func run(_ control: VehicleControl) async {
        guard let current = session else { return }
        busy = true
        toast = "正在下发「\(control.title)」…"
        errorText = ""
        defer { busy = false }
        do {
            let seq = Crypto.randomHex(bytes: 16) + String(Int.random(in: 1000...9999))
            var command: [(String, J)] = [("controlType", .s(control.type))]
            if let body = control.body {
                command.append(("cmdBody", body))
            }
            var payload: [(String, J)] = [
                ("vin", .s(current.vin)),
                ("seqNo", .s(seq)),
                ("sendType", .i(0)),
                ("commands", .arr([.obj(command)]))
            ]
            if !control.timely {
                payload.append(("isSaveConfig", .null))
            }
            let body = dotNetJSON(.obj(payload))
            let path = control.timely ? C.pathBtTimely : C.pathBtSend
            _ = try await btRequest(method: "POST", path: path, body: body,
                                    parameter: "json=" + body, query: "", vin: current.vin)
            toast = "「\(control.title)」已下发，等待车辆执行"
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            try await fetchStatus()
            toast = "「\(control.title)」已下发 · 车况已刷新"
        } catch {
            errorText = error.localizedDescription
            toast = ""
        }
    }

    // MARK: - 网络

    private func gAppPost(path: String, body: String, token: String?) async throws -> Any {
        let url = C.gAppBase + path
        var headers: [String: String] = [
            "AppId": C.gAppId,
            "SourceApp": C.sourceApp,
            "SourceType": C.sourceType,
            "SourceAppVer": C.sourceAppVer,
            "SourceAppCode": C.sourceAppCode,
            "Timestamp": GwmAPI.nowSecondsMs(),
            "DeviceId": deviceId,
            "NoteId": C.noteId,
            "Accept-Encoding": "gzip",
            "User-Agent": C.userAgent,
            "Content-Type": "application/json; charset=UTF-8"
        ]
        if let token = token, !token.isEmpty {
            headers["Authorization"] = token
        }
        if let current = session, !current.gToken.isEmpty {
            headers["G-TOKEN"] = current.gToken
            headers["ssoId"] = current.ssoId
            if !current.beanId.isEmpty {
                headers["beanId"] = current.beanId
            }
        }
        var lower: [String: String] = [:]
        for (key, value) in headers {
            lower[key.lowercased()] = value
        }
        headers["Sign"] = Crypto.defaultSign(method: "POST", url: url, rawBody: body, headers: lower)

        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        return try await perform(request)
    }

    private func btRequest(method: String, path: String, body: String?, parameter: String,
                           query: String, vin: String, extra: [String: String] = [:]) async throws -> Any {
        let timestamp = GwmAPI.nowMs()
        let nonce = String(Crypto.sha256Hex(Crypto.randomHex(bytes: 16).uppercased()).prefix(16))
        var headers: [String: String] = [
            "bt-auth-appkey": C.btAppKey,
            "bt-auth-nonce": nonce,
            "bt-auth-timestamp": timestamp,
            "rs": "2",
            "appId": C.btAppId,
            "brand": "10",
            "terminal": "GW_APP_GWM",
            "enterPriseId": "CC01",
            "cVer": C.sourceAppVer,
            "tenantId": "1",
            "operatorRole": "0",
            "Accept-Encoding": "gzip",
            "User-Agent": C.userAgent
        ]
        headers["bt-auth-sign"] = Crypto.beanTechSign(method: method, path: path,
                                                      nonce: nonce, timestamp: timestamp,
                                                      parameter: parameter)
        if let current = session, !current.btAccessToken.isEmpty {
            headers["accessToken"] = current.btAccessToken
            headers["beanId"] = current.beanId
            headers["vin"] = vin
            headers["tokenId"] = current.autoTokenId
        }
        for (key, value) in extra where !value.isEmpty {
            headers[key] = value
        }
        if body != nil {
            headers["Content-Type"] = "application/json; charset=UTF-8"
        }

        var request = URLRequest(url: URL(string: C.gateBase + path + query)!)
        request.httpMethod = method
        if let body = body {
            request.httpBody = Data(body.utf8)
        }
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        return try await perform(request)
    }

    private func perform(_ request: URLRequest) async throws -> Any {
        var data = Data()
        var code = 0
        do {
            let result = try await URLSession.shared.data(for: request)
            data = result.0
            code = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            throw GWMError.net(error.localizedDescription)
        }
        if code != 200 {
            let snippet = String(data: data.prefix(200), encoding: .utf8) ?? ""
            throw GWMError.http(code, snippet)
        }
        return try decodeEnvelope(data)
    }

    private func decodeEnvelope(_ data: Data) throws -> Any {
        guard let root = try? JSONSerialization.jsonObject(with: data) else {
            throw GWMError.api("响应不是 JSON")
        }
        guard let dict = root as? [String: Any] else { return root }
        if let rawCode = dict["code"] {
            let code = text(rawCode) ?? ""
            if !code.isEmpty && !["0", "200", "000000"].contains(code) {
                let message = text(dict["description"]) ?? text(dict["msg"]) ?? ""
                throw GWMError.api("接口返回 code \(code) \(message)")
            }
        }
        var payload: Any = dict["data"] ?? dict
        if let wrapped = payload as? String, wrapped.hasPrefix("G_A(") {
            if let plain = Crypto.gADecrypt(wrapped),
               let plainData = plain.data(using: .utf8),
               let object = try? JSONSerialization.jsonObject(with: plainData) {
                payload = object
            }
        }
        return payload
    }

    // MARK: - 工具

    private func text(_ value: Any?) -> String? {
        guard let value = value else { return nil }
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private func persist() {
        guard let current = session, let data = try? JSONEncoder().encode(current) else { return }
        UserDefaults.standard.set(data, forKey: storeKey)
    }

    static func nowMs() -> String {
        String(Int(Date().timeIntervalSince1970 * 1000))
    }

    static func nowSecondsMs() -> String {
        String(Int(Date().timeIntervalSince1970) * 1000)
    }

    static func chinaTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
        formatter.dateFormat = "yyyyMMddHHmmss"
        let milliseconds = Int(Date().timeIntervalSince1970 * 1000) % 1000
        return formatter.string(from: Date()) + String(format: "%03d", milliseconds)
    }

    static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}
