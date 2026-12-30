import Foundation
import Observation

final class Dated {
  var before: UInt8 = 1
  var date = Date(timeIntervalSinceReferenceDate: 5)
  var identifier = UUID(uuidString: "00112233-4455-6677-8899-AABBCCDDEEFF")
  var last: Date?
  var after = 7
}

class Held: NSObject {
  var before: UInt8 = 1
  var bytes = Data([1, 2, 3])
  @objc var after = 7
}

final class HeldAndMore: Held {
  var url = URL(string: "https://example.org/a")
  @objc var last = 9
}

@Observable final class Observed {
  var before: UInt8 = 1
  var after = 7
}

func report(_ label: String, _ passed: Bool) {
  print("classfields: \(label) \(passed ? "OK" : "WRONG")")
  fflush(stdout)
}

let dated = Dated()
dated.last = dated.date.addingTimeInterval(1)
report("systemType", dated.before == 1 && dated.date.timeIntervalSinceReferenceDate == 5 && dated.identifier?.uuid.15 == 0xFF
  && dated.last?.timeIntervalSinceReferenceDate == 6 && dated.after == 7)

let held = Held()
held.bytes.append(4)
report("runtimeType", held.before == 1 && held.bytes == Data([1, 2, 3, 4]) && held.after == 7)
report("objectiveC", (held.value(forKey: "after") as? Int) == 7 && class_getInstanceSize(Held.self) >= 16)

let more = HeldAndMore()
more.bytes.append(5)
report("subclass", more.bytes.count == 4 && more.after == 7 && more.url?.host == "example.org" && (more.value(forKey: "last") as? Int) == 9)

nonisolated(unsafe) var changed = false
let observed = Observed()
withObservationTracking { _ = observed.after } onChange: { changed = true }
observed.after = 8
report("observable", changed && observed.before == 1 && observed.after == 8)

print("classfields: done")
fflush(stdout)
exit(0)
