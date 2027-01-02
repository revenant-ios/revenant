local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

function main()
    local out = workspace.run("backports-tests", "CloudKitCredentials")
    local flags = {"-fobjc-arc", "-w", "-g", "-O1", "-fsanitize=address", "-mmacosx-version-min=10.15",
        "-DREVENANT_GATEWAY", "-D__IPHONE_OS_VERSION_MAX_ALLOWED=260000", "-DREVENANT_CANDIDATE",
        "-I", path.join(backports, "src", "CloudKit"), "-I", path.join(backports, "src")}
    local objects = {}
    for _, source in ipairs(os.files(path.join(backports, "src", "CloudKit", "*.m"))) do
        local object = path.join(out, path.basename(source) .. ".o")
        os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", object, source}))
        table.insert(objects, object)
    end
    local test = path.join(out, "credentials.o")
    os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", test, path.join(backports, "tests", "CloudKit", "credentials.m")}))
    table.insert(objects, test)
    local binary = path.join(out, "credentials")
    os.vrunv("xcrun", table.join({"clang", "-fobjc-arc", "-g", "-fsanitize=address", "-o", binary}, objects,
        {"-framework", "Foundation", "-framework", "CoreLocation", "-framework", "Security", "-lz"}))

    local run = os.iorunv(binary, {})
    local checks, failures = run:match("CREDENTIALS checks=(%d+) failures=(%d+)")
    assert(checks, "the credentials run printed no summary")
    local failed = {}
    for line in run:gmatch("[^\n]+") do
        if line:find("^FAIL ") then
            table.insert(failed, line)
        end
    end
    assert(tonumber(failures) == 0 and #failed == 0, string.format("%d credential checks fail:\n%s", #failed, table.concat(failed, "\n")))
    assert(tonumber(checks) >= 17,string.format("the credentials run made %s checks, fewer than declared", checks))
    print(string.format("CloudKit credentials: %s checks pass: query escaping, keychain round trip, no bundled API token, error mapping, default database", checks))
end
