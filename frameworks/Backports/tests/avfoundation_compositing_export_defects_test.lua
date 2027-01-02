local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "compositing_export_defects_main.m")
local COMPOSITING = {
    path.join(SOURCES, "AVAssetExportSession+CustomCompositor9.m"),
    path.join(SOURCES, "AVAsynchronousVideoCompositionRequest9.m"),
    path.join(SOURCES, "AVVideoCompositionRenderContext9.m"),
    path.join(SOURCES, "AVVideoComposition+CustomCompositor9.m"),
    path.join(SOURCES, "RevenantCompositing9.m"),
}

local EXPECTED = {
    {"dropped", "handler 1", "the handler runs after the session is dropped by the caller"},
    {"cancel", "status 5 error none handler 1 compositorCancel yes outputExists 0", "cancelExport: Cancelled, no error, one handler call, the pending requests cancelled, the output removed"},
    {"truncated", "status 4 outputExists 0", "an input that ends early fails the export and leaves no output"},
    {"format", "status 3 source 420v error none", "a compositor asking for 420v source frames gets them"},
    {"mix", "status 3 rms 0.0", "an audio mix with volume 0 makes the output silent"},
    {"twoAudio", "status 3 audioTracks 1 loud 1", "two audio tracks without a mix come out as one track that carries both, the first silent and the second audible"},
    {"metadata", "status 3 items 1 title revenant-title moovFirst 1", "the metadata is carried and shouldOptimizeForNetworkUse puts moov first"},
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

function main()
    local work = workspace.fresh("avfoundation-compositing-export-defects")
    local program = path.join(work, "defects")
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "AVFoundation",
                   "-framework", "CoreMedia", "-framework", "CoreVideo", "-framework", "CoreGraphics"}
    os.vrunv(clang(), table.join(flags, {MAIN}, COMPOSITING, {"-o", program}))
    local text = os.iorunv(program, {work})
    local results = {}
    for line in string.gmatch(text, "CHECK ([^\n]*)") do
        local name, rest = string.match(line, "^(%S+) (.*)$")
        results[name] = rest
    end
    local failures = {}
    for _, expectation in ipairs(EXPECTED) do
        local name, value, meaning = expectation[1], expectation[2], expectation[3]
        local got = results[name]
        if got ~= value then
            table.insert(failures, string.format("%s: %s\n    expected: %s\n    got:      %s", name, meaning, value, tostring(got)))
        end
    end
    assert(#failures == 0, "the export differs from the AVFoundation export:\n  " .. table.concat(failures, "\n  "))
    os.tryrm(work)
    print(string.format("AVFOUNDATION_COMPOSITING_EXPORT_DEFECTS_TEST passed (%d checks agree with the AVFoundation export)", #EXPECTED))
end
