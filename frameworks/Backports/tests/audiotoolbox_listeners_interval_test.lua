local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "AudioToolbox", "listeners_interval_main.m")
local SOURCE = path.join(BACKPORTS, "src", "AudioToolbox", "RevenantAUListeners.m")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "AudioToolbox"}
    os.vrunv(clang(), table.join(flags, sources, {"-o", output}))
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
    local work = workspace.fresh("audiotoolbox-listeners-interval")
    local oracle = lines_of(os.iorunv(build(work, "oracle_interval", {MAIN}), {}))
    assert(#oracle == 2, "the macOS interval run printed " .. #oracle .. " lines")
    local backport = lines_of(os.iorunv(build(work, "backport_interval", {MAIN, SOURCE}), {}))
    assert(#backport == #oracle and backport[1] == oracle[1] and backport[2] == oracle[2],
        "the notification interval differs from the AudioToolbox framework:\n  macOS: " .. table.concat(oracle, " | ") .. "\n  backport: " .. table.concat(backport, " | "))
    os.tryrm(work)
    print(string.format("AUDIOTOOLBOX_LISTENERS_INTERVAL_TEST passed (%s; %s)", oracle[1], oracle[2]))
end
