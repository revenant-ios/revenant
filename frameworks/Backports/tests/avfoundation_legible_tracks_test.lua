local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "legible_tracks_main.m")
local LEGIBLE = {
    path.join(SOURCES, "AVPlayerItemLegibleOutput7.m"),
    path.join(SOURCES, "AVPlayerItemLegibleCues7.m"),
    path.join(SOURCES, "AVPlayerItem+LegibleOutput7.m"),
    path.join(SOURCES, "RevenantVideoOutputItem.m"),
}

local CUE = {en = "Cue eng", fr = "Cue fra", de = "Cue deu"}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

function main()
    local work = workspace.fresh("avfoundation-legible-tracks")
    local program = path.join(work, "legible_tracks")
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SOURCES, "-framework", "Foundation", "-framework", "AVFoundation",
                   "-framework", "CoreMedia", "-framework", "CoreVideo"}
    os.vrunv(clang(), table.join(flags, {MAIN}, LEGIBLE, {"-o", program}))
    local movie = path.join(work, "legible-tracks.mov")
    local text = os.iorunv(program, {movie})
    local options, delivered = 0, {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        if string.match(line, "^OPTION ") then
            options = options + 1
        end
        local language, texts = string.match(line, "^DELIVERED language (%S+) texts (.*)$")
        if language then
            table.insert(delivered, {language = language, texts = texts})
        end
    end
    assert(options >= 6, "the asset has fewer than six legible options (" .. options .. "); it needs three subtitle tracks with their forced variants")
    assert(#delivered == options, "the run did not select and play every option (" .. #delivered .. " of " .. options .. ")")
    local failures = {}
    for _, entry in ipairs(delivered) do
        local expected = CUE[entry.language]
        assert(expected, "no cue for language " .. entry.language)
        if entry.texts ~= expected then
            table.insert(failures, string.format("option %s: delivered '%s', its own track says '%s'", entry.language, entry.texts, expected))
        end
    end
    assert(#failures == 0, "an option delivers text that is not its own track's cue (missing, or another track's):\n  " .. table.concat(failures, "\n  "))
    os.tryrm(work)
    print(string.format("AVFOUNDATION_LEGIBLE_TRACKS_TEST passed (%d options of three tracks each deliver their own track's text)", options))
end
