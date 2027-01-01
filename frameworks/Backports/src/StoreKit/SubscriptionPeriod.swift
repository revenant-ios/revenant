import Foundation

public typealias SubscriptionPeriod = Product.SubscriptionPeriod

extension Product {
    public struct SubscriptionPeriod: Equatable, Hashable, Sendable, CustomDebugStringConvertible {
        public enum Unit: Equatable, Hashable, Sendable, Comparable, CustomDebugStringConvertible {
            case day
            case week
            case month
            case year

            var ordinal: Int {
                switch self {
                case .day: return 0
                case .week: return 1
                case .month: return 2
                case .year: return 3
                }
            }

            var name: String {
                switch self {
                case .day: return "Day"
                case .week: return "Week"
                case .month: return "Month"
                case .year: return "Year"
                }
            }

            public var localizedDescription: String {
                name
            }

            public static func == (lhs: Unit, rhs: Unit) -> Bool {
                lhs.ordinal == rhs.ordinal
            }

            public static func < (lhs: Unit, rhs: Unit) -> Bool {
                lhs.ordinal < rhs.ordinal
            }

            public var debugDescription: String {
                name
            }

            var calendarComponent: Calendar.Component {
                switch self {
                case .day: return .day
                case .week: return .weekOfYear
                case .month: return .month
                case .year: return .year
                }
            }
        }

        public let unit: Unit
        public let value: Int

        init(unit: Unit, value: Int) {
            self.unit = unit
            self.value = value
        }

        public static func == (lhs: SubscriptionPeriod, rhs: SubscriptionPeriod) -> Bool {
            lhs.unit == rhs.unit && lhs.value == rhs.value
        }

        public static var weekly: SubscriptionPeriod {
            SubscriptionPeriod(unit: .week, value: 1)
        }

        public static var monthly: SubscriptionPeriod {
            SubscriptionPeriod(unit: .month, value: 1)
        }

        public static var yearly: SubscriptionPeriod {
            SubscriptionPeriod(unit: .year, value: 1)
        }

        public static var everyThreeDays: SubscriptionPeriod {
            SubscriptionPeriod(unit: .day, value: 3)
        }

        public static var everyTwoWeeks: SubscriptionPeriod {
            SubscriptionPeriod(unit: .week, value: 2)
        }

        public static var everyTwoMonths: SubscriptionPeriod {
            SubscriptionPeriod(unit: .month, value: 2)
        }

        public static var everyThreeMonths: SubscriptionPeriod {
            SubscriptionPeriod(unit: .month, value: 3)
        }

        public static var everySixMonths: SubscriptionPeriod {
            SubscriptionPeriod(unit: .month, value: 6)
        }

        public var debugDescription: String {
            value == 1 ? "1 \(unit.name)" : "\(value) \(unit.name)s"
        }

        public func dateRange(referenceDate: Date = Date()) -> Range<Date> {
            let upperBound: Date! = Calendar(identifier: .gregorian).date(
                byAdding: unit.calendarComponent,
                value: value,
                to: referenceDate
            )
            return referenceDate..<upperBound
        }

        public func formatted<S>(_ format: S, referenceDate: Date = Date()) -> S.FormatOutput
            where S: FormatStyle, S.FormatInput == Range<Date> {
            format.format(dateRange(referenceDate: referenceDate))
        }
    }
}

extension DateComponents {
    public init(subscriptionPeriod period: Product.SubscriptionPeriod) {
        self.init()
        switch period.unit {
        case .day:
            day = period.value
        case .week:
            weekOfMonth = period.value
        case .month:
            month = period.value
        case .year:
            year = period.value
        }
    }
}
