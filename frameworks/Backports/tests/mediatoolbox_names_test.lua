local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "MediaToolbox", "names_main.m")
local SOURCE = path.join(BACKPORTS, "src", "MediaToolbox", "RevenantMediaToolboxNames.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", path.join(TESTS, "MediaToolbox"), "-framework", "Foundation"}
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
    local work = workspace.fresh("mediatoolbox-names")

    local oracle = lines_of(os.iorunv(build(work, "oracle_names", {MAIN}, {"-framework", "CoreMedia", "-framework", "MediaToolbox"}), {}))
    assert(#oracle > 100, "the macOS MediaToolbox run printed too few names: " .. #oracle)

    local backport = lines_of(os.iorunv(build(work, "backport_names", {MAIN, SOURCE}, {"-framework", "CoreMedia"}), {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the MediaToolbox names differ from the framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("MEDIATOOLBOX_NAMES_TEST passed (%d lines agree with the MediaToolbox framework)", #oracle))
end
