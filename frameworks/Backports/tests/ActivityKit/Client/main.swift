import ActivityKit
import Foundation

struct DeliveryAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var driverName: String
        var arrival: Date
    }

    var orderNumber: String
}

@available(iOS 16.1, *)
func startDelivery(order: String) async throws -> Activity<DeliveryAttributes>? {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
        return nil
    }
    let attributes = DeliveryAttributes(orderNumber: order)
    let state = DeliveryAttributes.ContentState(driverName: "Driver", arrival: Date().addingTimeInterval(600))
    let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(900), relevanceScore: 0.5)
    return try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard)
}

@available(iOS 16.1, *)
func arrive(_ activity: Activity<DeliveryAttributes>) async {
    let state = DeliveryAttributes.ContentState(driverName: "Driver", arrival: Date())
    let alert = AlertConfiguration(title: "Delivered", body: "Your order has arrived", sound: .default)
    await activity.update(using: state, alertConfiguration: alert)
    await activity.end(using: nil, dismissalPolicy: .after(Date().addingTimeInterval(60)))
}

@available(iOS 16.1, *)
func requestMessage(for error: Error) -> String {
    switch error as? ActivityAuthorizationError {
    case .unsupported?:
        return "Live Activities are not supported on this device"
    case .denied?:
        return "Live Activities are turned off"
    default:
        return "The activity could not be requested"
    }
}

@available(iOS 16.1, *)
func watchEnablement() async {
    for await enabled in ActivityAuthorizationInfo().activityEnablementUpdates {
        print("enabled: \(enabled)")
    }
}

@available(iOS 16.1, *)
func watchStates(of activity: Activity<DeliveryAttributes>) async {
    for await state in activity.activityStateUpdates {
        print("state: \(state)")
    }
}

@available(iOS 16.1, *)
func watchContent(of activity: Activity<DeliveryAttributes>) async {
    for await content in activity.contentUpdates {
        print("driver: \(content.state.driverName)")
    }
}

@available(iOS 16.1, *)
func watchNewActivities() async {
    for await activity in Activity<DeliveryAttributes>.activityUpdates {
        print("order: \(activity.attributes.orderNumber)")
    }
}

@available(iOS 16.1, *)
func runDelivery() async {
    do {
        if let activity = try await startDelivery(order: "1") {
            await arrive(activity)
        }
    } catch {
        print(requestMessage(for: error))
    }
}
