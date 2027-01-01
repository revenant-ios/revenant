local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local SRC = path.absolute(path.join(TESTS, "..", "src"))
local MAIN = path.join(TESTS, "archived_settings", "main.m")
local SOURCES = {
    path.join(SRC, "WebKit", "WKWebViewConfiguration.m"),
    path.join(SRC, "WebKit", "WKWebsiteDataStore.m"),
    path.join(SRC, "WebKit", "WKUserContentController.m"),
    path.join(SRC, "AuthenticationServices", "ASPasswordCredential.m"),
}

local function tool(arguments)
    return os.iorunv("xcrun", table.join({"--sdk", "macosx"}, arguments)):trim()
end

local function build(work, name, sources, defines)
    local sdk = tool({"--show-sdk-path"})
    local output = path.join(work, name)
    os.vrunv(tool({"--find", "clang"}), table.join({"-O1", "-fobjc-arc", "-w", "-target", "arm64-apple-ios17.0-macabi", "-isysroot", sdk,
        "-iframework", path.join(sdk, "System", "iOSSupport", "System", "Library", "Frameworks"),
        "-framework", "UIKit", "-framework", "Foundation", "-framework", "WebKit", "-framework", "AuthenticationServices"},
        defines, {MAIN}, sources, {"-o", output}))
    return output
end

local function write(program, folder)
    os.mkdir(folder)
    os.vrunv(program, {"write", folder})
    return folder
end

local function read(program, folder)
    return os.iorunv(program, {"read", folder}):trim()
end

function main()
    local work = workspace.fresh("archived-settings")
    local apple = build(work, "apple", {}, {})
    local ours = build(work, "ours", SOURCES, {})
    local control = build(work, "control", SOURCES, {"-DARCHIVED_SETTINGS_NEGATIVE_CONTROL"})
    local apple_archives = write(apple, path.join(work, "apple-archives"))
    local our_archives = write(ours, path.join(work, "our-archives"))
    local control_archives = write(control, path.join(work, "control-archives"))

    local expected = read(apple, apple_archives)
    assert(expected:find("agent=Example/2", 1, true) and expected:find("user=someone password=secret", 1, true),
        "Apple's classes did not read their own archives:\n" .. expected)
    for name, actual in pairs({
        ["our classes, our archives"] = read(ours, our_archives),
        ["our classes, Apple's archives"] = read(ours, apple_archives),
        ["Apple's classes, our archives"] = read(apple, our_archives)
    }) do
        assert(actual == expected, string.format("%s\nexpected:\n%s\nactual:\n%s", name, expected, actual))
    end
    assert(read(ours, control_archives) ~= expected, "the negative control passed: a changed setting compared equal")

    os.tryrm(work)
    print("ARCHIVED_SETTINGS_TEST passed: three ways of reading agree with Apple's classes, the negative control differs")
end
