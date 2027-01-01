local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

function main()
    local out = workspace.run("backports-tests", "CloudKitRecord")
    local oracle = path.join(out, "cloudkit_record")
    local case = path.join(backports, "tests", "runtime", "cases", "cloudkit_record.m")
    local runner = path.join(backports, "tests", "CloudKit", "host_runner.m")
    os.vrunv("xcrun", {"clang", "-fobjc-arc", "-w", "-DREVENANT_BACKPORTS_LIB=\"/nonexistent\"", "-framework", "Foundation",
        "-framework", "CloudKit", "-framework", "CoreLocation", "-o", oracle, case, runner})
    local text = os.iorunv(oracle, {})
    local differing = {}
    for line in text:gmatch("[^\n]+") do
        if line:find("^check FAIL") then
            table.insert(differing, line)
        end
    end
    local cases, checks, failures = text:match("REVENANT%-HOST cases=(%d+) checks=(%d+) failures=(%d+)")
    assert(checks, "the host run printed no summary")
    assert(tonumber(checks) >= 140, string.format("the host run made %s checks, fewer than the case declares", checks))
    assert(tonumber(failures) == 0 and #differing == 0, string.format("%d checks of the runtime case differ from macOS CloudKit:\n%s",
        #differing, table.concat(differing, "\n")))
    print(string.format("CloudKit record: %s checks of the runtime case equal macOS CloudKit", checks))
end
