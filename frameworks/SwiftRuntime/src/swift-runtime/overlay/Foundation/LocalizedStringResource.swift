import Foundation

@preconcurrency public protocol _FormatSpecifiable: Equatable, Sendable {
    associatedtype _Arg: CVarArg, Sendable
    var _arg: _Arg { get }
}

extension Int: _FormatSpecifiable {
    public var _arg: Int64 { return Int64(self) }
}

extension Int8: _FormatSpecifiable {
    public var _arg: Int32 { return Int32(self) }
}

extension Int16: _FormatSpecifiable {
    public var _arg: Int32 { return Int32(self) }
}

extension Int32: _FormatSpecifiable {
    public var _arg: Int32 { return Int32(self) }
}

extension Int64: _FormatSpecifiable {
    public var _arg: Int64 { return Int64(self) }
}

extension UInt: _FormatSpecifiable {
    public var _arg: UInt64 { return UInt64(self) }
}

extension UInt8: _FormatSpecifiable {
    public var _arg: UInt32 { return UInt32(self) }
}

extension UInt16: _FormatSpecifiable {
    public var _arg: UInt32 { return UInt32(self) }
}

extension UInt32: _FormatSpecifiable {
    public var _arg: UInt32 { return UInt32(self) }
}

extension UInt64: _FormatSpecifiable {
    public var _arg: UInt64 { return UInt64(self) }
}

extension Float: _FormatSpecifiable {
    public var _arg: Float { return self }
}

extension Double: _FormatSpecifiable {
    public var _arg: Double { return self }
}

extension CGFloat: _FormatSpecifiable {
    public var _arg: CGFloat { return self }
}

public protocol CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { get }
}

extension String {
    public struct LocalizationOptions {
        public var replacements: [any CVarArg]?

        public init() {}
    }

    public struct LocalizationValue: Equatable, ExpressibleByStringInterpolation {
        public typealias StringLiteralType = String

        public enum Placeholder: Codable, Hashable, Sendable {
            case int
            case uint
            case float
            case double
            case object

            fileprivate var specifier: String {
                switch self {
                case .int: return "%lld"
                case .uint: return "%llu"
                case .float: return "%f"
                case .double: return "%lf"
                case .object: return "%@"
                }
            }

            fileprivate var unfilled: any CVarArg {
                switch self {
                case .int: return Int64(0)
                case .uint: return UInt64(0)
                case .float: return Float(0)
                case .double: return Double(0)
                case .object: return "(null)" as NSString
                }
            }
        }

        fileprivate struct Formatted: Hashable, @unchecked Sendable {
            let format: AnyHashable
            let value: AnyHashable?
            let output: (Locale) -> String

            static func == (lhs: Formatted, rhs: Formatted) -> Bool {
                guard lhs.format == rhs.format else { return false }
                if lhs.value != nil || rhs.value != nil { return lhs.value == rhs.value }
                return lhs.output(.current) == rhs.output(.current)
            }

            func hash(into hasher: inout Hasher) {
                hasher.combine(format)
            }
        }

        fileprivate enum Argument: Equatable, @unchecked Sendable {
            case string(String)
            case int32(Int32)
            case uint32(UInt32)
            case int64(Int64)
            case uint64(UInt64)
            case float(Float)
            case double(Double)
            case cgfloat(CGFloat)
            case date(Date)
            case object(NSObject)
            case localizedStringResource(LocalizedStringResource)
            case placeholder(Placeholder)
            case formatted(Formatted)

            init(_ argument: any CVarArg) {
                switch argument {
                case let value as Int32: self = .int32(value)
                case let value as UInt32: self = .uint32(value)
                case let value as Int64: self = .int64(value)
                case let value as UInt64: self = .uint64(value)
                case let value as Float: self = .float(value)
                case let value as Double: self = .double(value)
                case let value as CGFloat: self = .cgfloat(value)
                default: self = .string(String(describing: argument))
                }
            }

            func value(locale: Locale, replacements: inout ArraySlice<any CVarArg>) -> any CVarArg {
                switch self {
                case .string(let value): return value as NSString
                case .int32(let value): return value
                case .uint32(let value): return value
                case .int64(let value): return value
                case .uint64(let value): return value
                case .float(let value): return value
                case .double(let value): return value
                case .cgfloat(let value): return value
                case .date(let value): return value as NSDate
                case .object(let value): return value
                case .localizedStringResource(let value): return String(localized: value) as NSString
                case .formatted(let value): return value.output(locale) as NSString
                case .placeholder(let value):
                    guard let replacement = replacements.popFirst() else { return value.unfilled }
                    if let text = replacement as? String { return text as NSString }
                    return replacement
                }
            }
        }

        public struct StringInterpolation: StringInterpolationProtocol, Sendable {
            public typealias StringLiteralType = String

            fileprivate var key = ""
            fileprivate var arguments: [Argument] = []

            public init(literalCapacity: Int, interpolationCount: Int) {
                key.reserveCapacity(literalCapacity + interpolationCount * 4)
                arguments.reserveCapacity(interpolationCount)
            }

            fileprivate mutating func append(_ argument: Argument, specifier: String = "%@") {
                key += specifier
                arguments.append(argument)
            }

            public mutating func appendLiteral(_ literal: String) {
                for character in literal {
                    key.append(character)
                    if character == "%" { key.append(character) }
                }
            }

            public mutating func appendInterpolation(_ string: String) {
                append(.string(string))
            }

            public mutating func appendInterpolation(_ substring: Substring) {
                append(.string(String(substring)))
            }

            @available(*, deprecated, message: "Localized string interpolation produces an unlocalized, debug description for this type of value. Use String(describing:) to make this explicit and silence this warning or provide a different value that has built-in support for localization.")
            public mutating func appendInterpolation<T>(_ object: T) {
                append(.string(String(describing: object)))
            }

            public mutating func appendInterpolation<Subject>(_ subject: Subject) where Subject: NSObject {
                append((subject as? NSDate).map { .date($0 as Date) } ?? .object(subject))
            }

            public mutating func appendInterpolation<T>(_ value: T) where T: _FormatSpecifiable {
                appendInterpolation(value, specifier: specifier(of: T.self))
            }

            public mutating func appendInterpolation<T>(_ value: T, specifier: String) where T: _FormatSpecifiable {
                append(Argument(value._arg), specifier: specifier)
            }

            public mutating func appendInterpolation(placeholder: Placeholder) {
                append(.placeholder(placeholder), specifier: placeholder.specifier)
            }

            public mutating func appendInterpolation(placeholder: Placeholder, specifier: String) {
                append(.placeholder(placeholder), specifier: specifier)
            }

            @preconcurrency public mutating func appendInterpolation<T, F>(_ value: T, format: F)
                where T: Sendable, T == F.FormatInput, F: FormatStyle, F: Sendable, F.FormatOutput == String {
                append(.formatted(Formatted(format: AnyHashable(format), value: value as? AnyHashable) { locale in
                    format.locale(locale).format(value)
                }))
            }

            public mutating func appendInterpolation(_ attrStr: AttributedString) {
                append(.string(NSAttributedString(attrStr).string))
            }

            public mutating func appendInterpolation<T>(_ value: T) where T: CustomLocalizedStringResourceConvertible {
                append(.localizedStringResource(value.localizedStringResource))
            }

            private func specifier(of type: Any.Type) -> String {
                switch type {
                case is Int.Type, is Int64.Type: return "%lld"
                case is Int8.Type, is Int16.Type, is Int32.Type: return "%d"
                case is UInt.Type, is UInt64.Type: return "%llu"
                case is UInt8.Type, is UInt16.Type, is UInt32.Type: return "%u"
                case is Float.Type: return "%f"
                case is Double.Type, is CGFloat.Type: return "%lf"
                default: return "%@"
                }
            }
        }

        fileprivate let key: String
        fileprivate let arguments: [Argument]

        public init(_ value: String) {
            key = value
            arguments = []
        }

        public init(stringLiteral value: String) {
            self.init(value)
        }

        public init(stringInterpolation: StringInterpolation) {
            key = stringInterpolation.key
            arguments = stringInterpolation.arguments
        }

        fileprivate func text(_ format: String, locale: Locale, options: LocalizationOptions) -> String {
            if arguments.isEmpty { return format }
            var replacements = (options.replacements ?? [])[...]
            return String(format: format, locale: locale, arguments: arguments.map { $0.value(locale: locale, replacements: &replacements) })
        }
    }

    fileprivate init(key: String, value: LocalizationValue, options: LocalizationOptions, table: String?, bundle: Bundle, locale: Locale) {
        let format = bundle.localizedString(forKey: key, value: value.key, table: table)
        self = value.text(format, locale: locale, options: options)
    }

    public init(localized keyAndValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self.init(localized: keyAndValue, options: LocalizationOptions(), table: table, bundle: bundle, locale: locale, comment: comment)
    }

    public init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self.init(localized: key, defaultValue: defaultValue, options: LocalizationOptions(), table: table, bundle: bundle, locale: locale, comment: comment)
    }

    public init(localized keyAndValue: LocalizationValue, options: LocalizationOptions, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self.init(key: keyAndValue.key, value: keyAndValue, options: options, table: table, bundle: bundle ?? .main, locale: locale)
    }

    public init(localized key: StaticString, defaultValue: LocalizationValue, options: LocalizationOptions, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self.init(key: key.description, value: defaultValue, options: options, table: table, bundle: bundle ?? .main, locale: locale)
    }

    @_disfavoredOverload public init(localized resource: LocalizedStringResource) {
        self.init(localized: resource, options: LocalizationOptions())
    }

    @_disfavoredOverload public init(localized resource: LocalizedStringResource, options: LocalizationOptions) {
        self.init(key: resource.key, value: resource.defaultValue, options: options, table: resource.table,
                  bundle: resource.localization, locale: resource.locale)
    }
}

extension String.LocalizationValue: @unchecked Sendable {}

extension String.LocalizationValue: Codable {
    private enum CodingKeys: String, CodingKey {
        case arguments
        case key
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(arguments, forKey: .arguments)
        try container.encode(key, forKey: .key)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        arguments = try container.decode([Argument].self, forKey: .arguments)
        key = try container.decode(String.self, forKey: .key)
    }
}

extension String.LocalizationValue.Argument: Codable {
    private enum Kind: String, CodingKey {
        case string, int32, uint32, int64, uint64, float, double, cgfloat, date, localizedStringResource, placeholder
    }

    private enum Position: String, CodingKey {
        case _0
    }

    private static func exact(_ number: NSNumber) -> Self {
        if let value = Int32(exactly: number) { return .int32(value) }
        if let value = Int64(exactly: number) { return .int64(value) }
        if let value = UInt64(exactly: number) { return .uint64(value) }
        if let value = Float(exactly: number) { return .float(value) }
        return .double(number.doubleValue)
    }

    func encode(to encoder: any Encoder) throws {
        func put<T: Encodable>(_ value: T, _ kind: Kind) throws {
            var container = encoder.container(keyedBy: Kind.self)
            var associated = container.nestedContainer(keyedBy: Position.self, forKey: kind)
            try associated.encode(value, forKey: ._0)
        }
        switch self {
        case .string(let value): try put(value, .string)
        case .int32(let value): try put(value, .int32)
        case .uint32(let value): try put(value, .uint32)
        case .int64(let value): try put(value, .int64)
        case .uint64(let value): try put(value, .uint64)
        case .float(let value): try put(value, .float)
        case .double(let value): try put(value, .double)
        case .cgfloat(let value): try put(Double(value), .cgfloat)
        case .date(let value): try put(value, .date)
        case .localizedStringResource(let value): try put(value, .localizedStringResource)
        case .placeholder(let value): try put(value, .placeholder)
        case .formatted(let value): try put(value.output(.current), .string)
        case .object(let value):
            if let number = value as? NSNumber {
                try Self.exact(number).encode(to: encoder)
            } else {
                try put(value.description, .string)
            }
        }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Kind.self)
        guard let kind = container.allKeys.first, container.allKeys.count == 1 else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "A localization argument has exactly one kind."))
        }
        let associated = try container.nestedContainer(keyedBy: Position.self, forKey: kind)
        switch kind {
        case .string: self = .string(try associated.decode(String.self, forKey: ._0))
        case .int32: self = .int32(try associated.decode(Int32.self, forKey: ._0))
        case .uint32: self = .uint32(try associated.decode(UInt32.self, forKey: ._0))
        case .int64: self = .int64(try associated.decode(Int64.self, forKey: ._0))
        case .uint64: self = .uint64(try associated.decode(UInt64.self, forKey: ._0))
        case .float: self = .float(try associated.decode(Float.self, forKey: ._0))
        case .double: self = .double(try associated.decode(Double.self, forKey: ._0))
        case .cgfloat: self = .cgfloat(CGFloat(try associated.decode(Double.self, forKey: ._0)))
        case .date: self = .date(try associated.decode(Date.self, forKey: ._0))
        case .localizedStringResource: self = .localizedStringResource(try associated.decode(LocalizedStringResource.self, forKey: ._0))
        case .placeholder: self = .placeholder(try associated.decode(String.LocalizationValue.Placeholder.self, forKey: ._0))
        }
    }
}

public struct LocalizedStringResource: Equatable, Codable, CustomLocalizedStringResourceConvertible, ExpressibleByStringInterpolation, @unchecked Sendable {
    public typealias StringLiteralType = String
    public typealias StringInterpolation = String.LocalizationValue.StringInterpolation

    public enum BundleDescription: Sendable {
        case main
        case forClass(AnyClass)
        case atURL(URL)
    }

    public let key: String
    private let value: [String.LocalizationValue]
    public let table: String?
    public var locale: Locale
    private let bundleURL: URL

    public var defaultValue: String.LocalizationValue { return value[0] }
    public var bundle: BundleDescription { return .atURL(bundleURL) }
    public var localizedStringResource: LocalizedStringResource { return self }

    private init(key: String, value: String.LocalizationValue, table: String?, locale: Locale, bundle: BundleDescription) {
        self.key = key
        self.value = [value]
        self.table = table
        self.locale = locale
        switch bundle {
        case .main: bundleURL = Bundle.main.bundleURL
        case .forClass(let type): bundleURL = Bundle(for: type).bundleURL
        case .atURL(let url): bundleURL = url
        }
    }

    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.init(key: keyAndValue.key, value: keyAndValue, table: table, locale: locale, bundle: bundle)
    }

    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.init(key: key.description, value: defaultValue, table: table, locale: locale, bundle: bundle)
    }

    @_disfavoredOverload public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: Bundle, comment: StaticString? = nil) {
        self.init(keyAndValue, table: table, locale: locale, bundle: .atURL(bundle.bundleURL), comment: comment)
    }

    @_disfavoredOverload public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: Bundle, comment: StaticString? = nil) {
        self.init(key, defaultValue: defaultValue, table: table, locale: locale, bundle: .atURL(bundle.bundleURL), comment: comment)
    }

    public init(stringLiteral value: String) {
        self.init(String.LocalizationValue(stringLiteral: value))
    }

    public init(stringInterpolation: StringInterpolation) {
        self.init(String.LocalizationValue(stringInterpolation: stringInterpolation))
    }

    fileprivate var localization: Bundle {
        guard let bundle = Bundle(url: bundleURL) else { return .main }
        if locale == .current { return bundle }
        let chosen = Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: [locale.identifier])
        guard let name = chosen.first, let path = bundle.path(forResource: name, ofType: "lproj") else { return bundle }
        return Bundle(path: path) ?? bundle
    }

    private enum CodingKeys: String, CodingKey {
        case bundleURL
        case defaultValue
        case key
        case locale
        case table
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(bundleURL, forKey: .bundleURL)
        try container.encode(defaultValue, forKey: .defaultValue)
        try container.encode(key, forKey: .key)
        try container.encode(locale, forKey: .locale)
        try container.encodeIfPresent(table, forKey: .table)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(key: try container.decode(String.self, forKey: .key),
                  value: try container.decode(String.LocalizationValue.self, forKey: .defaultValue),
                  table: try container.decodeIfPresent(String.self, forKey: .table),
                  locale: try container.decode(Locale.self, forKey: .locale),
                  bundle: .atURL(try container.decode(URL.self, forKey: .bundleURL)))
    }
}
