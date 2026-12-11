import Foundation

struct VehicleStatus {
    let raw: [String: Any]

    init(dict: [String: Any]) {
        self.raw = VehicleStatus.lowerAll(dict) as? [String: Any] ?? [:]
    }

    private var vs: [String: Any] {
        (raw["vehiclestatusinfo"] as? [String: Any]) ?? [:]
    }

    private var door: [String: Any] {
        (vs["door"] as? [String: Any]) ?? [:]
    }

    private var windows: [String: Any] {
        (vs["windows"] as? [String: Any]) ?? [:]
    }

    private var tirePress: [String: Any] {
        (vs["tirepress"] as? [String: Any]) ?? [:]
    }

    private var tireTemp: [String: Any] {
        (vs["tiretemp"] as? [String: Any]) ?? [:]
    }

    // MARK: - 基础信息

    var updated: Date? {
        let value = raw["acquisitiontime"] as? NSNumber
        guard let ms = value?.doubleValue, ms > 0 else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }

    var longitude: Double? { (raw["longitude"] as? NSNumber)?.doubleValue }
    var latitude: Double? { (raw["latitude"] as? NSNumber)?.doubleValue }

    var mileage: String? { VehicleStatus.valueWithUnit(vs["mileage"]) }
    var fuelVolume: String? { VehicleStatus.valueWithUnit(vs["remainoil"]) }
    var evPercent: String? { VehicleStatus.valueWithUnit(vs["remainelectricpercent"]) }
    var range: String? { VehicleStatus.valueWithUnit(vs["premileage"] ?? raw["premileage"]) }
    var cabinTemp: String? { VehicleStatus.valueWithUnit(vs["cbntemp"] ?? vs["incartemperature"]) }

    // MARK: - 状态

    var engineState: Int? {
        guard let s = vs["enginests"] as? String else { return nil }
        return Int(s)
    }

    var engineText: String {
        switch engineState {
        case 0: return "已熄火"
        case 1: return "启动中"
        case 2: return "运行中"
        default: return "未知"
        }
    }

    var acOn: Bool? { VehicleStatus.flag(vs["airconditionsts"]) }

    var locked: Bool? {
        if let direct = VehicleStatus.invertedFlag(vs["escllocksts"]) { return direct }
        return VehicleStatus.invertedFlag(door["maindrvedoorlocksts"])
    }

    /// 开着的位置名
    var openDoors: [String] {
        var list: [String] = []
        if VehicleStatus.flag(door["maindrvedoorsts"]) == true { list.append("左前门") }
        if VehicleStatus.flag(door["vicedoorsts"]) == true { list.append("右前门") }
        if VehicleStatus.flag(door["lbdoorsts"]) == true { list.append("左后门") }
        if VehicleStatus.flag(door["rbdoorsts"]) == true { list.append("右后门") }
        if VehicleStatus.flag(door["backdoorsts"] ?? door["tailgateopenupsts"]) == true { list.append("后备箱") }
        if VehicleStatus.flag(vs["enginedoorsts"]) == true { list.append("引擎盖") }
        return list
    }

    var openWindows: [String] {
        var list: [String] = []
        if VehicleStatus.positionOpen(windows["lfwinposnsts"], closed: "1") { list.append("左前窗") }
        if VehicleStatus.positionOpen(windows["rfwinposnsts"], closed: "1") { list.append("右前窗") }
        if VehicleStatus.positionOpen(windows["lbwinposnsts"], closed: "1") { list.append("左后窗") }
        if VehicleStatus.positionOpen(windows["rbwinposnsts"], closed: "1") { list.append("右后窗") }
        if VehicleStatus.positionOpen(windows["skylightsts"], closed: "3") { list.append("天窗") }
        return list
    }

    struct Tire {
        let title: String
        let pressure: String
        let temperature: String
    }

    var tires: [Tire] {
        let defs: [(String, String, String)] = [
            ("左前", "lftirepressval", "lftiretempval"),
            ("右前", "rftirepressval", "rftiretempval"),
            ("左后", "lbtirepressval", "lbtiretempval"),
            ("右后", "rbtirepressval", "rbtiretempval")
        ]
        return defs.map { item in
            Tire(title: item.0,
                 pressure: VehicleStatus.kPaToBar(tirePress[item.1]),
                 temperature: VehicleStatus.valueWithUnit(tireTemp[item.2]) ?? "--")
        }
    }

    // MARK: - 工具

    static func lowerAll(_ value: Any) -> Any {
        if let dict = value as? [String: Any] {
            var out: [String: Any] = [:]
            for (k, v) in dict {
                out[k.lowercased()] = lowerAll(v)
            }
            return out
        }
        if let array = value as? [Any] {
            return array.map { lowerAll($0) }
        }
        return value
    }

    static func flag(_ value: Any?) -> Bool? {
        guard let value = value else { return nil }
        if let number = value as? NSNumber { return number.intValue != 0 }
        if let text = value as? String {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if trimmed == "1" { return true }
            if trimmed == "0" { return false }
        }
        return nil
    }

    /// "0" = 已锁 / 已关 → true
    static func invertedFlag(_ value: Any?) -> Bool? {
        guard let result = flag(value) else { return nil }
        return !result
    }

    static func positionOpen(_ value: Any?, closed: String) -> Bool {
        guard let value = value else { return false }
        let text: String
        if let number = value as? NSNumber {
            text = String(number.intValue)
        } else if let raw = value as? String {
            text = raw.trimmingCharacters(in: .whitespaces)
        } else {
            return false
        }
        if text == "--" || text.isEmpty { return false }
        return text != closed
    }

    static func valueWithUnit(_ value: Any?) -> String? {
        guard let value = value else { return nil }
        if let number = value as? NSNumber { return number.stringValue }
        guard let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed == "--" { return nil }
        let parts = trimmed.split(separator: ",", maxSplits: 1)
        if parts.count == 2 {
            return String(parts[0]) + " " + String(parts[1])
        }
        return trimmed
    }

    static func kPaToBar(_ value: Any?) -> String {
        guard let text = valueWithUnit(value) else { return "--" }
        let parts = text.split(separator: " ")
        guard let first = parts.first, let kPa = Double(first) else { return text }
        return String(format: "%.1f bar", kPa / 100)
    }
}
