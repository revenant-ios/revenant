local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "legible_automatic_main.m")
local TRACKS = path.join(TESTS, "AVFoundation", "legible_tracks_main.m")
local LEGIBLE = {
    path.join(SOURCES, "AVPlayerItemLegibleOutput7.m"),
    path.join(SOURCES, "AVPlayerItemLegibleCues7.m"),
    path.join(SOURCES, "AVPlayerItem+LegibleOutput7.m"),
    path.join(SOURCES, "AVPlayerItem+AutomaticSelection7.m"),
    path.join(SOURCES, "RevenantVideoOutputItem.m"),
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, defines)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SOURCES, "-framework", "Foundation", "-framework", "AVFoundation",
                   "-framework", "CoreMedia", "-framework", "CoreVideo", "-framework", "CoreGraphics", "-framework", "QuartzCore"}
    os.vrunv(clang(), table.join(flags, defines or {}, sources, {"-o", output}))
    return output
end

local function lines(text)
    local found = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(found, line)
    end
    return found
end

function main()
    local work = workspace.fresh("avfoundation-automatic-selection")
    local movie = path.join(work, "subtitles.mov")
    os.iorunv(build(work, "tracks", {TRACKS}), {movie})
    local reference = lines(os.iorunv(build(work, "reference", {MAIN}), {movie}))
    local exchanged = lines(os.iorunv(build(work, "exchanged", table.join({MAIN}, LEGIBLE)), {movie}))
    local direct = lines(os.iorunv(build(work, "direct", table.join({MAIN}, LEGIBLE), {"-DREVENANT_DIRECT"}), {movie}))
    assert(#reference == 7 and reference[6] == "MATCH yes", "macOS: automatic selection after a manual choice must give the automatic choice: " .. table.concat(reference, " | "))
    assert(reference[3] == "MANUAL 12" and reference[5] == "AFTER 11", "macOS: the manual choice is the French option and the automatic one is English: " .. table.concat(reference, " | "))
    assert(reference[4] == "RETURNS at once" and reference[7] == "LATER MANUAL 12", "macOS: the call returns at once and a later manual choice stays: " .. table.concat(reference, " | "))
    for _, run in ipairs({{"exchanged", exchanged}, {"direct", direct}}) do
        assert(#run[2] == 7, run[1] .. " printed " .. #run[2] .. " lines")
        for index = 1, 7 do
            assert(run[2][index] == reference[index], run[1] .. " differs from macOS on line " .. index .. ": expected '" .. reference[index] .. "', got '" .. tostring(run[2][index]) .. "'")
        end
    end
    os.tryrm(work)
    print("AVFOUNDATION_AUTOMATIC_SELECTION_TEST passed (after a manual choice, automatic selection gives the automatic choice on macOS, the exchanged path and the added path; the call returns at once, and a later manual choice stays)")
end
