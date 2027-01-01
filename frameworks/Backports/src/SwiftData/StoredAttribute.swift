import Foundation
import CoreData

protocol OptionalValue {
    static var wrapped: any Any.Type { get }
    static var nothing: Any { get }
    var content: Any? { get }
}

extension Optional: OptionalValue {
    static var wrapped: any Any.Type { Wrapped.self }
    static var nothing: Any { Optional<Wrapped>.none as Any }
    var content: Any? { flatMap { flattened($0) } }
}

func flattened(_ value: Any) -> Any? {
    guard let optional = value as? any OptionalValue else { return value }
    return optional.content
}

func unwrapped(_ type: any Any.Type) -> any Any.Type {
    var type = type
    while let optional = type as? any OptionalValue.Type { type = optional.wrapped }
    return type
}

enum StoredAttribute {
    case string, integer, real, bool, date, data, decimal, uuid, url, coded, transformed

    init(_ valueType: any Any.Type, transformable: Bool) {
        let type = unwrapped(valueType)
        if transformable {
            self = .transformed
        } else if type == String.self {
            self = .string
        } else if type == Bool.self {
            self = .bool
        } else if type == Date.self {
            self = .date
        } else if type == Data.self {
            self = .data
        } else if type == Decimal.self {
            self = .decimal
        } else if type == UUID.self {
            self = .uuid
        } else if type == URL.self {
            self = .url
        } else if type is any FixedWidthInteger.Type {
            self = .integer
        } else if type is any BinaryFloatingPoint.Type {
            self = .real
        } else {
            self = .coded
        }
    }

    var coreDataType: NSAttributeType {
        switch self {
        case .string, .uuid, .url: return .stringAttributeType
        case .integer: return .integer64AttributeType
        case .real: return .doubleAttributeType
        case .bool: return .booleanAttributeType
        case .date: return .dateAttributeType
        case .data, .coded: return .binaryDataAttributeType
        case .decimal: return .decimalAttributeType
        case .transformed: return .transformableAttributeType
        }
    }

    func isOrderedByStore(as valueType: any Any.Type) -> Bool {
        switch self {
        case .string, .real, .bool, .date, .decimal: return true
        case .integer: return unwrapped(valueType) != UInt64.self
        default: return false
        }
    }

    func store(_ value: Any, as valueType: any Any.Type) -> Any? {
        guard let value = flattened(value) else { return nil }
        switch self {
        case .string: return (value as? String).map { $0 as NSString }
        case .bool: return (value as? Bool).map { NSNumber(value: $0) }
        case .date: return (value as? Date).map { $0 as NSDate }
        case .data: return (value as? Data).map { $0 as NSData }
        case .uuid: return (value as? UUID).map { $0.uuidString as NSString }
        case .url: return (value as? URL).map { $0.absoluteString as NSString }
        case .integer:
            return (value as? any BinaryInteger).map { NSNumber(value: Int64(truncatingIfNeeded: $0)) }
        case .real:
            if let whole = value as? any BinaryInteger { return NSNumber(value: Double(whole)) }
            return (value as? any BinaryFloatingPoint).map { NSNumber(value: double($0)) }
        case .decimal:
            if let decimal = value as? Decimal { return NSDecimalNumber(decimal: decimal) }
            if let whole = value as? any BinaryInteger {
                return NSDecimalNumber(decimal: Decimal(Int64(truncatingIfNeeded: whole)))
            }
            return (value as? Double).map { NSDecimalNumber(decimal: Decimal($0)) }
        case .coded:
            guard let type = unwrapped(valueType) as? any Encodable.Type else { return nil }
            return encoded(value, as: type).map { $0 as NSData }
        case .transformed:
            return value as AnyObject
        }
    }

    func load<Value>(_ stored: Any, as type: Value.Type) -> Value? {
        let wanted = unwrapped(type)
        switch self {
        case .uuid: return (stored as? String).flatMap { UUID(uuidString: $0) } as? Value
        case .url: return (stored as? String).flatMap { URL(string: $0) } as? Value
        case .bool: return (stored as? NSNumber)?.boolValue as? Value
        case .decimal: return (stored as? NSDecimalNumber)?.decimalValue as? Value
        case .integer:
            guard let number = stored as? NSNumber, let integer = wanted as? any FixedWidthInteger.Type else { return nil }
            return whole(number.int64Value, as: integer) as? Value
        case .real:
            guard let number = stored as? NSNumber, let real = wanted as? any BinaryFloatingPoint.Type else { return nil }
            return fraction(number.doubleValue, as: real) as? Value
        case .coded:
            guard let data = stored as? Data, let coded = wanted as? any Decodable.Type else { return nil }
            return decoded(data, as: coded) as? Value
        case .string, .date, .data, .transformed: return stored as? Value
        }
    }
}

private func double<Number: BinaryFloatingPoint>(_ value: Number) -> Double { Double(value) }

private func whole<Number: FixedWidthInteger>(_ value: Int64, as type: Number.Type) -> Any {
    Number(truncatingIfNeeded: value)
}

private func fraction<Number: BinaryFloatingPoint>(_ value: Double, as type: Number.Type) -> Any { Number(value) }

private func encoded<Coded: Encodable>(_ value: Any, as type: Coded.Type) -> Data? {
    guard let value = value as? Coded else { return nil }
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    do {
        return try encoder.encode([value])
    } catch {
        preconditionFailure("a value of \(Coded.self) cannot be stored: \(error)")
    }
}

private func decoded<Coded: Decodable>(_ data: Data, as type: Coded.Type) -> Any? {
    try? PropertyListDecoder().decode([Coded].self, from: data).first
}
