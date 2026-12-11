import Foundation

/// 保持键顺序的 JSON 值，用于生成与官方 .NET 服务端一致的紧凑 JSON
indirect enum J {
    case s(String)
    case i(Int)
    case d(Double)
    case b(Bool)
    case null
    case arr([J])
    case obj([(String, J)])
}

func dotNetJSON(_ value: J) -> String {
    switch value {
    case .s(let text):
        return quote(text)
    case .i(let number):
        return String(number)
    case .d(let number):
        return String(number)
    case .b(let flag):
        return flag ? "true" : "false"
    case .null:
        return "null"
    case .arr(let items):
        return "[" + items.map { dotNetJSON($0) }.joined(separator: ",") + "]"
    case .obj(let pairs):
        return "{" + pairs.map { quote($0.0) + ":" + dotNetJSON($0.1) }.joined(separator: ",") + "}"
    }
}

private func quote(_ text: String) -> String {
    var out = "\""
    for scalar in text.unicodeScalars {
        switch scalar {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default:
            if scalar.value < 0x20 || scalar.value > 0x7E {
                if scalar.value > 0xFFFF {
                    let v = scalar.value - 0x10000
                    let high = 0xD800 + (v >> 10)
                    let low = 0xDC00 + (v & 0x3FF)
                    out += String(format: "\\u%04X\\u%04X", Int(high), Int(low))
                } else {
                    out += String(format: "\\u%04X", Int(scalar.value))
                }
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
    }
    out += "\""
    return out
}
