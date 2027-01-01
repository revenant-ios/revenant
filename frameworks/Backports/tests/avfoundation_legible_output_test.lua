local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "legible_output_main.m")
local LEGIBLE = {
    path.join(SOURCES, "AVPlayerItemLegibleOutput7.m"),
    path.join(SOURCES, "AVPlayerItemLegibleCues7.m"),
    path.join(SOURCES, "AVPlayerItem+LegibleOutput7.m"),
}

local RECORDED = {
    "callback at 0.000 strings []",
    "callback at 0.500 strings [First cue]",
    "callback at 1.500 strings []",
    "callback at 1.800 strings [Second cue]",
    "callback at 2.800 strings []",
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function lines_of(text)
    local lines = {}
    for line in string.gmatch(text, "([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

function main()
    local work = workspace.fresh("avfoundation-legible-output")
    local program = path.join(work, "legible_output")
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "AVFoundation", "-framework", "CoreMedia"}
    os.vrunv(clang(), table.join(flags, {MAIN}, LEGIBLE, {"-o", program}))
    local lines = lines_of(os.iorunv(program, {}))

    local delivered = {}
    for _, line in ipairs(lines) do
        if string.match(line, "^callback at ") then
            table.insert(delivered, line)
        end
    end
    local differing = {}
    for index = 1, math.max(#RECORDED, #delivered) do
        if RECORDED[index] ~= delivered[index] then
            table.insert(differing, string.format("callback %d\n    recorded: %s\n    backport:  %s", index, tostring(RECORDED[index]), tostring(delivered[index])))
        end
    end
    assert(#differing == 0, "the legible output delivers other strings than the AVFoundation recording:\n  " .. table.concat(differing, "\n  ") .. "\nall lines:\n  " .. table.concat(lines, "\n  "))

    os.tryrm(work)
    print(string.format("AVFOUNDATION_LEGIBLE_OUTPUT_TEST passed (%d callbacks agree with the recorded AVPlayerItemLegibleOutput sequence)", #delivered))
end
