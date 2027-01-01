local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

function main()
    local out = workspace.run("backports-tests", "CloudKitRequestBodies")
    local flags = {"-fobjc-arc", "-w", "-mmacosx-version-min=10.15", "-DREVENANT_GATEWAY", "-D__IPHONE_OS_VERSION_MAX_ALLOWED=260000",
        "-DREVENANT_CANDIDATE", "-I", path.join(backports, "src", "CloudKit"), "-I", path.join(backports, "src")}
    local objects = {}
    for _, source in ipairs(os.files(path.join(backports, "src", "CloudKit", "*.m"))) do
        local object = path.join(out, path.basename(source) .. ".o")
        os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", object, source}))
        table.insert(objects, object)
    end
    local guard = path.join(out, "sign_guard.o")
    os.vrunv("xcrun", {"clang", "-c", "-w", "-o", guard, path.join(backports, "tests", "CloudKit", "sign_guard.c")})
    table.insert(objects, guard)
    local test = path.join(out, "request_bodies.o")
    os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", test, path.join(backports, "tests", "CloudKit", "request_bodies.m")}))
    table.insert(objects, test)
    local binary = path.join(out, "request_bodies")
    os.vrunv("xcrun", table.join({"clang", "-fobjc-arc", "-o", binary}, objects,
        {"-framework", "Foundation", "-framework", "CoreLocation", "-framework", "Security", "-lz"}))
    local text = os.iorunv(binary, {out})
    local failed = {}
    for line in text:gmatch("[^\n]+") do
        if line:find("^FAIL ") then
            table.insert(failed, line)
        end
    end
    local checks, failures = text:match("REQUEST%-BODIES checks=(%d+) failures=(%d+)")
    assert(checks, "the request-body run printed no summary")
    assert(tonumber(checks) >= 101, string.format("the request-body run made %s checks, fewer than declared", checks))
    assert(tonumber(failures) == 0 and #failed == 0, string.format("%d request-body checks fail:\n%s", #failed, table.concat(failed, "\n")))
    print(string.format("CloudKit request bodies: %s checks pass", checks))
end
