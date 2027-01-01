import("fixtures")
local layout = import("revenant.apple.device_layout", {anonymous = true})

local ROOT = path.absolute(path.join(os.scriptdir(), "..", ".."))

local SOURCES = {
    ["Package.swift"] = [[
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "hello", targets: [.target(name: "CHello"), .executableTarget(name: "hello", dependencies: ["CHello"])])
]],
    ["Sources/CHello/include/hello.h"] = "int hello_c(void);\n",
    ["Sources/CHello/hello.c"] = "#include \"hello.h\"\nint hello_c(void) { return 7; }\n",
    ["Sources/hello/main.swift"] = [[
import Foundation
import CHello
print("\(["a", "b"].map { $0.uppercased() }.joined()) \(hello_c()) \(NSString(string: "x/y").lastPathComponent)")
]]
}

local function libraries(binary)
    local names = {}
    for line in os.iorunv("xcrun", {"otool", "-L", binary}):gmatch("\n%s+(%S+)") do
        table.insert(names, line)
    end
    return names
end

function failures()
    local found = {}
    local folder = path.absolute(fixtures.scratch())
    local written, package = path.join(folder, "sdk"), path.join(folder, "package")
    for name, text in pairs(SOURCES) do
        io.writefile(path.join(package, name), text)
    end
    os.vrunv(os.programfile(), {"swift-sdk", "-P", ROOT, written}, {curdir = ROOT})
    local entries = os.filedirs(path.join(written, "*"))
    if #entries ~= 1 or path.filename(entries[1]) ~= "revenant-ios.artifactbundle" then
        table.insert(found, "the command leaves more than the bundle: " .. table.concat(entries, ", "))
    end
    for _, configuration in ipairs({"debug", "release"}) do
        local build = path.join(folder, "build")
        os.vrunv("swift", {"build", "--package-path", package, "--swift-sdks-path", written, "--swift-sdk", "revenant-ios",
                           "--build-system", "native", "-c", configuration, "--scratch-path", build})
        local binary = path.join(build, configuration, "hello")
        local runtime
        for _, name in ipairs(libraries(binary)) do
            if name:startswith(layout.lib_root() .. "/org.revenant.swift-runtime-") then
                runtime = runtime or name:endswith("/libswiftCore.dylib")
            elseif path.filename(name):startswith("libswift") then
                table.insert(found, configuration .. ": the program links " .. name .. ", which iOS 6 has not")
            end
        end
        if not runtime then
            table.insert(found, configuration .. ": the program does not link revenant's Swift runtime")
        end
    end
    os.tryrm(folder)
    return found
end
