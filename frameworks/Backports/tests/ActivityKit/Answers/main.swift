import ActivityKit
import Foundation

struct Probe: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var value: Int
    }

    var name: String
}

print("enabled: \(ActivityAuthorizationInfo().areActivitiesEnabled)")
print("frequent pushes: \(ActivityAuthorizationInfo().frequentPushesEnabled)")
print("activities: \(Activity<Probe>.activities.count)")
print("push to start token: \(String(describing: Activity<Probe>.pushToStartToken))")
do {
    _ = try Activity.request(attributes: Probe(name: "probe"), contentState: Probe.ContentState(value: 1), pushType: nil)
    print("request: succeeded")
} catch {
    print("request: \(error)")
}
print("updates count: \(Activity<Probe>.activities.count)")
