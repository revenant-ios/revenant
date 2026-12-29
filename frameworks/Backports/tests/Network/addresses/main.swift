import Foundation
#if !REVENANT_BACKPORT
import Network
#endif

let samples = [
    "fe80000100000000000000000000002a",
    "fe8003e700000000000000000000002a",
    "ff020001000000000000000000000001",
    "ff010001000000000000000000000001",
    "20010db8000100000000000000000001",
    "fe80000000000000d25794fffe356fda",
]

for hex in samples {
    let bytes = stride(from: 0, to: hex.count, by: 2).map { offset -> UInt8 in
        let start = hex.index(hex.startIndex, offsetBy: offset)
        return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)!
    }
    print(hex, IPv6Address(Data(bytes))!.debugDescription)
}
