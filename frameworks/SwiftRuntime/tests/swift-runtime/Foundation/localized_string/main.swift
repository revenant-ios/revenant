import Foundation

let bundle = Bundle(path: CommandLine.arguments[1])!

func json<T: Encodable>(_ value: T) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return String(data: try! encoder.encode(value), encoding: .utf8)!
}

struct Named: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "conv \(5)" }
}

let name = "Ann"
let count = 3
let real = 2.5
let single: Float = 1.5
let byte: UInt8 = 7
let short: Int16 = 2
let unsigned: UInt = 9
let width: CGFloat = 2
let posix = Locale(identifier: "en_US")

func localized(_ value: String.LocalizationValue) -> String {
    return String(localized: value, bundle: bundle, locale: posix)
}

print("argument", localized("Hello \(name)"))
print("count", localized("\(count) files"))
print("tables", localized("plain"), String(localized: "plain", table: "Other", bundle: bundle))
print("percent", localized("100%"), localized("50% of \(count)"), localized("50%"), localized("a%%b"), localized("a%%b \(1)"))
print("order", localized("swap \(name) \("Bob")"))
print("numbers", localized("\(real) \(single) \(byte) \(Int32(-4)) \(count, specifier: "%d")"))
print("default", String(localized: "missing", defaultValue: "Default \(count)", bundle: bundle), String(localized: "plain", defaultValue: "D", bundle: bundle))
print("main", String(localized: "missing"))
let inner = LocalizedStringResource("Hello \(name)", bundle: .atURL(bundle.bundleURL))
print("nested", localized("nested \(inner)"), localized("<\(Named())>"))
print("others", localized("\(Substring("subs")) \(NSNumber(value: 4)) \(AttributedString("att"))"))
print("placeholders", localized("\(placeholder: .int) and \(placeholder: .object)"))
var options = String.LocalizationOptions()
options.replacements = [9, "obj"]
print("replaced", String(localized: "\(placeholder: .int) and \(placeholder: .object)", options: options, bundle: bundle, locale: posix))
print("language", String(localized: "plain", bundle: bundle, locale: Locale(identifier: "ru")))

let value: String.LocalizationValue = "Hello \(name) 5% \(count)"
print("value", json(value))
print("equal", value == "Hello \(name) 5% \(count)", value == "Hello \("Bob") 5% \(count)")
print("literal", json("50% off" as String.LocalizationValue), json("" as String.LocalizationValue), json(String.LocalizationValue("10%")))
print("kinds", json("\(single) \(byte) \(short) \(unsigned) \(width) \(NSNumber(value: 4)) \(placeholder: .uint)" as String.LocalizationValue))
for number in [NSNumber(value: 2.5), NSNumber(value: 1 << 40), NSNumber(value: UInt64.max), NSNumber(value: true), NSNumber(value: UInt32.max), NSNumber(value: 0.1)] {
    print("number", json("\(number)" as String.LocalizationValue))
}
print("objects", json("\("s" as NSString) \(NSDate(timeIntervalSince1970: 0))" as String.LocalizationValue))
print("decoded", try JSONDecoder().decode(String.LocalizationValue.self, from: Data(json(value).utf8)) == value)

let resource = LocalizedStringResource("Hello \(name)", locale: posix, bundle: .atURL(bundle.bundleURL))
var russian = resource
russian.locale = Locale(identifier: "ru")
print("resource", resource.key, resource.table ?? "none", String(localized: resource), String(localized: russian))
print("compared", resource == LocalizedStringResource("Hello \(name)", locale: posix, bundle: .atURL(bundle.bundleURL)), resource == russian)
let interpolated: LocalizedStringResource = "abc \(count)%"
print("interpolated", interpolated.key, String(localized: interpolated), interpolated.defaultValue == "abc \(count)%")
let keyed = LocalizedStringResource("k", defaultValue: "dv \(count)", table: "Other", bundle: .atURL(bundle.bundleURL))
print("keyed", keyed.key, keyed.table ?? "none", json(keyed.defaultValue), String(localized: keyed))
print("resource decoded", try JSONDecoder().decode(LocalizedStringResource.self, from: Data(json(resource).utf8)) == resource)
