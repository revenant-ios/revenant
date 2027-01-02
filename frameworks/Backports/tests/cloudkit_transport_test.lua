local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

function main()
    local out = workspace.run("backports-tests", "CloudKitTransport")
    local flags = {"-fobjc-arc", "-w", "-g", "-O1", "-fsanitize=address", "-mmacosx-version-min=10.15",
        "-DREVENANT_GATEWAY", "-D__IPHONE_OS_VERSION_MAX_ALLOWED=260000", "-DREVENANT_CANDIDATE",
        "-I", path.join(backports, "src", "CloudKit"), "-I", path.join(backports, "src")}
    local objects = {}
    for _, source in ipairs(os.files(path.join(backports, "src", "CloudKit", "*.m"))) do
        local object = path.join(out, path.basename(source) .. ".o")
        os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", object, source}))
        table.insert(objects, object)
    end
    local loopback = path.join(out, "revenant_loopback.o")
    os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", loopback, path.join(backports, "tests", "runtime", "app", "revenant_loopback.m")}))
    table.insert(objects, loopback)
    local test = path.join(out, "transport.o")
    os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", test, path.join(backports, "tests", "CloudKit", "transport.m")}))
    table.insert(objects, test)
    local binary = path.join(out, "transport")
    local info = path.join(backports, "tests", "CloudKit", "transport-Info.plist")
    os.vrunv("xcrun", table.join({"clang", "-fobjc-arc", "-g", "-fsanitize=address", "-o", binary}, objects,
        {"-framework", "Foundation", "-framework", "CoreLocation", "-framework", "Security", "-lz",
         "-Wl,-sectcreate,__TEXT,__info_plist," .. info}))

    local run = os.iorunv(binary, {})
    local checks, failures = run:match("TRANSPORT checks=(%d+) failures=(%d+)")
    assert(checks, "the transport run printed no summary")
    local failed = {}
    for line in run:gmatch("[^\n]+") do
        if line:find("^FAIL ") then
            table.insert(failed, line)
        end
    end
    assert(tonumber(failures) == 0 and #failed == 0, string.format("%d transport checks fail:\n%s", #failed, table.concat(failed, "\n")))
    assert(tonumber(checks) >= 19,string.format("the transport run made %s checks, fewer than declared", checks))
    print(string.format("CloudKit transport: %s checks pass: a lost connection and a 503 keep the token, a refusal deletes it, a store failure reports the operation's own answer, and a request awaited inside a completion finishes", checks))
end
