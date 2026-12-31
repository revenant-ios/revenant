local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

local function lines_of(text)
    local lines = {}
    for line in text:gmatch("[^\n]+") do
        table.insert(lines, line)
    end
    return lines
end

local EXPECTED_DIFFERENCES = {
    NSURLVolumeAvailableCapacityForImportantUsageKey = "the macOS volume counts purgeable space and this volume does not",
    NSURLVolumeAvailableCapacityForOpportunisticUsageKey = "the macOS volume withholds space reserved for important use",
    NSURLVolumeIsRootFileSystemKey = "macOS answers for the firmlinked data volume through its system volume",
    NSURLVolumeMountFromLocationKey = "macOS answers for the firmlinked data volume through its system volume",
}

local SYSTEM_VOLUME_PATHS = {["/"] = true, ["/usr/lib"] = true, ["/Applications/Safari.app"] = true}

function main()
    local out = workspace.run("backports-tests", "FoundationUrlResourceValues")
    local fixtures = path.join(out, "fixtures")
    os.mkdir(fixtures)
    local source = path.join(backports, "tests", "Foundation", "url_resource_values_test.m")
    local category = path.join(backports, "src", "Foundation")
    local keys = {"NSURLResourceKeys14.m", "NSURLResourceKeys16.m", "NSURLResourceKeys8.m", "NSURLVolumeKeys.m", "NSURLVolumeSharedKeys10.m",
                  "NSURLFileProtectionKeys9.m", "NSURLUbiquitousKeys145.m", "NSURLSharedItemKeys8.m", "NSURL+UbiquitousItemTransfer.m"}
    local oracle = path.join(out, "oracle")
    local candidate = path.join(out, "candidate")
    os.vrunv("xcrun", {"clang", "-fobjc-arc", "-Wall", "-Werror", "-framework", "Foundation", "-o", oracle, source})
    local flags = {"clang", "-fobjc-arc", "-DREVENANT_CANDIDATE", "-Wall", "-Werror", "-framework", "Foundation", "-framework", "CoreServices", "-I", category}
    local sources = {source, path.join(category, "RevenantResourceValues.m")}
    for _, name in ipairs(keys) do
        table.insert(sources, path.join(category, name))
    end
    os.vrunv("xcrun", table.join(flags, {"-o", candidate}, sources))
    local expected = lines_of(os.iorunv(oracle, {fixtures}))
    local actual = lines_of(os.iorunv(candidate, {fixtures}))
    assert(#expected == #actual, string.format("the oracle printed %d lines and the category %d", #expected, #actual))
    local different = {}
    for index = 1, #expected do
        if expected[index] ~= actual[index] then
            local label, key = expected[index]:match("^([^\t]*)\t([^\t]*)")
            table.insert(different, {label = label, key = key, want = expected[index], seen = actual[index]})
        end
    end
    local unexpected = 0
    for _, row in ipairs(different) do
        local allowed = EXPECTED_DIFFERENCES[row.key] ~= nil or (row.key == "NSURLFileProtectionKey" and row.label == "/tmp")
            or (row.key == "NSURLVolumeSupportsFileProtectionKey" and SYSTEM_VOLUME_PATHS[row.label])
        if not allowed then
            unexpected = unexpected + 1
            print(string.format("macOS: %s\ncategory: %s", row.want, row.seen))
        end
    end
    assert(unexpected == 0, string.format("%d answers of the category differ from macOS without a known reason", unexpected))
    print(string.format("URL resource values: %d of %d answers equal to macOS, %d differ for a known reason", #expected - #different, #expected, #different))
end
