local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

function main()
    local out = workspace.run("backports-tests", "CloudKitAssets")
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
    local test = path.join(out, "assets.o")
    os.vrunv("xcrun", table.join({"clang", "-c"}, flags, {"-o", test, path.join(backports, "tests", "CloudKit", "assets.m")}))
    table.insert(objects, test)
    local binary = path.join(out, "assets")
    local info = path.join(backports, "tests", "CloudKit", "transport-Info.plist")
    os.vrunv("xcrun", table.join({"clang", "-fobjc-arc", "-g", "-fsanitize=address", "-o", binary}, objects,
        {"-framework", "Foundation", "-framework", "CoreLocation", "-framework", "Security", "-lz",
         "-Wl,-sectcreate,__TEXT,__info_plist," .. info}))

    local folder = path.join(out, "fixtures")
    os.tryrm(folder)
    os.mkdir(folder)
    local run = os.iorunv(binary, {folder})
    local checks, failures = run:match("ASSETS checks=(%d+) failures=(%d+)")
    assert(checks, "the asset run printed no summary")
    local failed = {}
    for line in run:gmatch("[^\n]+") do
        if line:find("^FAIL ") then
            table.insert(failed, line)
        end
    end
    assert(tonumber(failures) == 0 and #failed == 0, string.format("%d asset checks fail:\n%s", #failed, table.concat(failed, "\n")))
    assert(tonumber(checks) >= 40, string.format("the asset run made %s checks, fewer than declared", checks))
    print(string.format("CloudKit assets: %s checks pass: a fetched asset is streamed to a file with its bytes, a short, refused or cancelled download leaves no file or partial file, a cached file is reused, and a list is refused on save and downloaded on fetch", checks))
end
