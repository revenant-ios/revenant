local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "legible_timing_main.m")
local LEGIBLE = {
    path.join(SOURCES, "AVPlayerItemLegibleOutput7.m"),
    path.join(SOURCES, "AVPlayerItemLegibleCues7.m"),
    path.join(SOURCES, "AVPlayerItem+LegibleOutput7.m"),
    path.join(SOURCES, "RevenantVideoOutputItem.m"),
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources)
    local program = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SOURCES, "-framework", "Foundation", "-framework", "AVFoundation",
                   "-framework", "CoreMedia", "-framework", "CoreVideo"}
    os.vrunv(clang(), table.join(flags, sources, {"-o", program}))
    return program
end

local function cases(program, directory)
    local found = {}
    for line in string.gmatch(os.iorunv(program, {directory}), "([^\n]*)\n") do
        if string.match(line, "^CASE ") then
            table.insert(found, line)
        end
    end
    return found
end

function main()
    local work = workspace.fresh("avfoundation-legible-timing")
    local reference = cases(build(work, "reference", {MAIN}), work)
    local backport = cases(build(work, "backport", table.join({MAIN}, LEGIBLE)), work)
    assert(#reference > 0, "the macOS reference printed no deliveries")
    assert(table.concat(reference, "\n") == table.concat(backport, "\n"),
           "the backport's legible deliveries differ from macOS.\nmacOS:\n" .. table.concat(reference, "\n") .. "\nbackport:\n" .. table.concat(backport, "\n"))
    os.tryrm(work)
    print(string.format("AVFOUNDATION_LEGIBLE_TIMING_TEST passed (%d lines of deliveries for selection inside a cue, seeks back and forward, empty cues and playback agree with macOS)", #reference))
end
