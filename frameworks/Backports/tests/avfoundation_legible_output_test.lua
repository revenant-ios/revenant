local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "legible_output_main.m")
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

function main()
    local work = workspace.fresh("avfoundation-legible-output")
    local program = path.join(work, "legible_output")
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SOURCES, "-framework", "Foundation", "-framework", "AVFoundation", "-framework", "CoreMedia"}
    os.vrunv(clang(), table.join(flags, {MAIN}, LEGIBLE, {"-o", program}))
    local text = os.iorunv(program, {})
    local checks = {}
    for line in string.gmatch(text, "CHECK ([^\n]*)") do
        local name, rest = string.match(line, "^(%S+) (.*)$")
        checks[name] = rest
    end
    local weak = checks.weakDelegate
    assert(weak == "deallocs 1 delegateNil 1", "the output holds its delegate strongly; AVFoundation holds it weakly (got: " .. tostring(weak) .. ")")
    assert(checks.utf16 == "big H\u{e9}llo little H\u{e9}llo", "tx3g text with a byte order mark is not decoded (got: " .. tostring(checks.utf16) .. ")")
    local playing = string.match(checks.playingNoSelection or "", "^callbacks (%d+) ticksPerSecond ([%d%.]+)")
    assert(playing ~= nil, "no playing check ran")
    local callbacks, ticks = string.match(checks.playingNoSelection, "^callbacks (%d+) ticksPerSecond ([%d%.]+)")
    assert(tonumber(callbacks) == 0, "a legible output delivers without a selected option (" .. callbacks .. " callbacks)")
    assert(tonumber(ticks) < 2, "the output wakes " .. ticks .. " times a second while playing with no selection")
    local paused = tonumber(string.match(checks.pausedNoSelection or "", "ticksPerSecond ([%d%.]+)"))
    assert(paused ~= nil and paused < 2, "the output wakes " .. tostring(paused) .. " times a second while paused")
    os.tryrm(work)
    print("AVFOUNDATION_LEGIBLE_OUTPUT_TEST passed (weak delegate, byte order mark, no callbacks without a selection, wakes below two a second)")
end
