local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCE = path.join(BACKPORTS, "src", "VideoSubscriberAccount", "VideoSubscriberAccount10.m")
local MAIN = path.join(TESTS, "VideoSubscriberAccount", "value_classes_main.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation"}
    os.vrunv(clang(), table.join(flags, extra or {}, sources, {"-o", output}))
    return output
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

function main()
    local work = workspace.fresh("video-subscriber-account")

    local oracle_binary = build(work, "oracle_vsa", {MAIN}, {"-framework", "VideoSubscriberAccount"})
    local bundle = path.join(work, "oracle.app")
    os.mkdir(path.join(bundle, "Contents", "MacOS"))
    os.cp(oracle_binary, path.join(bundle, "Contents", "MacOS", "oracle_vsa"))
    local plist = io.open(path.join(bundle, "Contents", "Info.plist"), "w")
    plist:write('<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>'
        .. '<key>CFBundleIdentifier</key><string>org.revenant.tests.videosubscriberaccount</string>'
        .. '<key>CFBundleExecutable</key><string>oracle_vsa</string>'
        .. '<key>CFBundleName</key><string>oracle_vsa</string>'
        .. '<key>CFBundlePackageType</key><string>APPL</string>'
        .. '<key>CFBundleVersion</key><string>1</string>'
        .. '</dict></plist>\n')
    plist:close()
    local oracle = lines_of(os.iorunv(path.join(bundle, "Contents", "MacOS", "oracle_vsa"), {}))
    assert(#oracle > 0, "the macOS VideoSubscriberAccount run printed nothing")

    local backport = lines_of(os.iorunv(build(work, "backport_vsa", {MAIN, SOURCE}, {"-DREVENANT_GATEWAY", "-I", path.join(BACKPORTS, "src")}), {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the value classes differ from the VideoSubscriberAccount framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("VIDEO_SUBSCRIBER_ACCOUNT_TEST passed (%d lines agree with the VideoSubscriberAccount framework)", #oracle))
end
