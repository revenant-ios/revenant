import Darwin
import Dispatch
import Foundation
import MachO
import UIKit

var failures = 0

func check(_ name: String, _ ok: Bool) {
    failures += ok ? 0 : 1
    print(ok ? "ok" : "FAIL", name)
}

struct Reading: Codable, Equatable {
    let name: String
    let values: [Double]
}

func image(of type: AnyClass) -> String {
    String(cString: class_getImageName(type)!)
}

let reading = Reading(name: "probe", values: [1.5, 2.25])
let encoded = try! JSONEncoder().encode(reading)
check("a value goes through JSON", try! JSONDecoder().decode(Reading.self, from: encoded) == reading)

let url = URLComponents(string: "https://example.org:81/a?b=c")!
check("url components", url.host == "example.org" && url.port == 81 && url.queryItems?.first?.value == "c")

let alert = UIAlertController(title: "t", message: "m", preferredStyle: .alert)
alert.addAction(UIAlertAction(title: "ok", style: .default))
check("alert controller", alert.title == "t" && alert.actions.count == 1)
check("the added class is the gateway's", image(of: UIAlertController.self) == "/private/var/revenant/lib/org.revenant.gateway/libUIKitGateway.dylib")
check("the old class is the system's", image(of: UIView.self) == "/System/Library/Frameworks/UIKit.framework/UIKit")

check("content sizes compare", UIContentSizeCategory.small < .large && !(UIContentSizeCategory.extraLarge <= .medium))
check("an accessibility size", UIContentSizeCategory.accessibilityLarge.isAccessibilityCategory && !UIContentSizeCategory.large.isAccessibilityCategory)

let queue = DispatchQueue(label: "probe")
check("a queue answers", queue.sync { [3, 1, 2].sorted() } == [1, 2, 3])

check("C++ of this SDK", String(cString: revenant_probe_number(0.1)) == "0.1")

let library = URL(fileURLWithPath: "/usr/lib")
let libraryValues = try! library.resourceValues(forKeys: [.isApplicationKey, .canonicalPathKey])
check("a folder is not an application, and its canonical path is itself", libraryValues.isApplication == false && libraryValues.canonicalPath == "/usr/lib")

var loaded: [String: Int] = [:]
for index in 0..<_dyld_image_count() {
    let name = (String(cString: _dyld_get_image_name(index)) as NSString).lastPathComponent
    loaded[name, default: 0] += 1
}
check("one Swift runtime", loaded["libswiftCore.dylib"] == 1 && loaded["libswiftFoundation.dylib"] == 1)

print("GATEWAY-DONE \(failures)")
