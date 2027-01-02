local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "playback_compositor_main.m")
local PLAYBACK = {
    path.join(SOURCES, "RevenantPlaybackEngine.m"),
    path.join(SOURCES, "RevenantCompositing9.m"),
    path.join(SOURCES, "AVPlayerItem+PlaybackCompositor9.m"),
    path.join(SOURCES, "RevenantVideoOutputItem.m"),
    path.join(SOURCES, "AVPlayerItemVideoOutput+PlaybackCompositor9.m"),
    path.join(SOURCES, "AVPlayerLayer+PlaybackCompositor9.m"),
    path.join(SOURCES, "AVPlayerItem+LegibleOutput7.m"),
    path.join(SOURCES, "AVPlayerItemLegibleCues7.m"),
    path.join(SOURCES, "AVPlayerItemLegibleOutput7.m"),
    path.join(SOURCES, "AVAssetExportSession+CustomCompositor9.m"),
    path.join(SOURCES, "AVAsynchronousVideoCompositionRequest9.m"),
    path.join(SOURCES, "AVVideoCompositionRenderContext9.m"),
    path.join(SOURCES, "AVVideoComposition+CustomCompositor9.m"),
}
local CHECKS = 14
local TRACKS = path.join(TESTS, "AVFoundation", "playback_tracks_main.m")
local LAYER = path.join(TESTS, "AVFoundation", "playback_layer_main.m")
local LAYER_CHECKS = 6
local OVERLAY = path.join(TESTS, "AVFoundation", "playback_overlay_main.m")
local OVERLAY_CHECKS = 14
local ASYNC = path.join(TESTS, "AVFoundation", "playback_async_main.m")
local ASYNC_CHECKS = 9
local FORMATS = path.join(TESTS, "AVFoundation", "playback_formats_main.m")
local FORMAT_CHECKS = 6
local CONVERT = path.join(TESTS, "AVFoundation", "playback_convert_main.m")
local CONVERT_CHECKS = 8

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SOURCES, "-framework", "Foundation", "-framework", "AVFoundation",
                   "-framework", "CoreMedia", "-framework", "CoreVideo", "-framework", "CoreGraphics", "-framework", "QuartzCore"}
    os.vrunv(clang(), table.join(flags, extra or {}, sources, {"-o", output}))
    return output
end

local function lines(text)
    local found = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(found, line)
    end
    return found
end

local function checks(program, movie)
    local found = {}
    for line in string.gmatch(os.iorunv(program, {movie}), "([^\n]*)\n") do
        if string.match(line, "^CHECK ") then
            table.insert(found, line)
        end
    end
    return found
end

local function shared(found)
    local kept = {}
    for _, line in ipairs(found) do
        if not string.match(line, "^CHECK backport_") then
            table.insert(kept, line)
        end
    end
    return kept
end

local function only_backport(found)
    local kept = {}
    for _, line in ipairs(found) do
        if string.match(line, "^CHECK backport_") then
            table.insert(kept, line)
        end
    end
    return kept
end

local function agree(work, name, main, movie, expected)
    local reference = shared(checks(build(work, name .. "_reference", {main}), movie))
    local found = checks(build(work, name .. "_backport", table.join({main}, PLAYBACK)), movie)
    local backport = shared(found)
    assert(#reference == expected, name .. ": the macOS reference printed " .. #reference .. " checks, expected " .. expected)
    for _, line in ipairs(reference) do
        assert(string.match(line, " yes$"), name .. ": the macOS reference does not hold: " .. line)
    end
    assert(#backport == #reference, name .. ": the backport printed " .. #backport .. " checks, the reference " .. #reference)
    for index, line in ipairs(reference) do
        assert(backport[index] == line, name .. ": the backport differs from macOS: expected '" .. line .. "', got '" .. tostring(backport[index]) .. "'")
    end
    for _, line in ipairs(only_backport(found)) do
        assert(string.match(line, " yes$"), name .. ": the backport check does not hold: " .. line)
    end
end

function main()
    local work = workspace.fresh("avfoundation-playback-compositor")
    local movie = path.join(work, "gradient.mov")
    local reference = checks(build(work, "reference", {MAIN}), movie)
    local backport = checks(build(work, "backport", table.join({MAIN}, PLAYBACK)), movie)
    assert(#reference == CHECKS, "the macOS reference printed " .. #reference .. " checks, expected " .. CHECKS)
    for _, line in ipairs(reference) do
        assert(string.match(line, " yes$"), "the macOS reference does not hold: " .. line)
    end
    assert(#backport == #reference, "the backport printed " .. #backport .. " checks, the reference " .. #reference)
    for index, line in ipairs(reference) do
        assert(backport[index] == line, "the backport differs from macOS: expected '" .. line .. "', got '" .. tostring(backport[index]) .. "'")
    end
    local two_tracks = lines(os.iorunv(build(work, "tracks_reference", {TRACKS}), {movie}))
    assert(two_tracks[1] == "STATUS 1" and two_tracks[2] == "ERROR no", "macOS plays the two-track composition: " .. table.concat(two_tracks, " | "))
    local refused = lines(os.iorunv(build(work, "tracks_backport", table.join({TRACKS}, PLAYBACK)), {movie}))
    assert(refused[1] == "STATUS 2" and refused[2] == "ERROR yes", "the backport must fail the item with an error for two tracks at once: " .. table.concat(refused, " | "))
    assert(string.match(refused[3] or "", "one video frame at a time"), "the error must say why: " .. table.concat(refused, " | "))
    local layer = lines(os.iorunv(build(work, "layer_backport", table.join({LAYER}, PLAYBACK)), {movie}))
    assert(#layer == LAYER_CHECKS, "the layer check printed " .. #layer .. " lines, expected " .. LAYER_CHECKS)
    for _, line in ipairs(layer) do
        assert(string.match(line, " yes$"), "the overlay does not hold: " .. line)
    end
    agree(work, "async", ASYNC, movie, ASYNC_CHECKS)
    agree(work, "formats", FORMATS, movie, FORMAT_CHECKS)
    local overlay = checks(build(work, "overlay_backport", table.join({OVERLAY}, PLAYBACK)), movie)
    assert(#overlay == OVERLAY_CHECKS, "the overlay check printed " .. #overlay .. " checks, expected " .. OVERLAY_CHECKS .. ": " .. table.concat(overlay, " | "))
    for _, line in ipairs(overlay) do
        assert(string.match(line, " yes$"), "the overlay lifecycle does not hold: " .. line)
    end
    local convert = checks(build(work, "convert", {CONVERT, path.join(SOURCES, "RevenantCompositing9.m")}, {"-g", "-fsanitize=address"}), movie)
    assert(#convert == CONVERT_CHECKS, "the conversion check printed " .. #convert .. " checks, expected " .. CONVERT_CHECKS)
    for _, line in ipairs(convert) do
        assert(string.match(line, " yes$"), "a pixel format conversion does not hold: " .. line)
    end
    os.tryrm(work)
    print(string.format("AVFOUNDATION_PLAYBACK_COMPOSITOR_TEST passed (%d checks of playback with a custom compositor agree with macOS; two video tracks at once fail the item with an error; the layer overlay holds composed frames; %d async and %d pixel-format checks agree with macOS; %d overlay lifecycle checks hold)", CHECKS, ASYNC_CHECKS, FORMAT_CHECKS, OVERLAY_CHECKS))
end
