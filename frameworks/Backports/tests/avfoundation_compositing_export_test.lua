local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SOURCES = path.join(BACKPORTS, "src", "AVFoundation")
local MAIN = path.join(TESTS, "AVFoundation", "compositing_export_main.m")
local COMPOSITING = {
    path.join(SOURCES, "AVAssetExportSession+CustomCompositor9.m"),
    path.join(SOURCES, "AVAsynchronousVideoCompositionRequest9.m"),
    path.join(SOURCES, "AVVideoCompositionRenderContext9.m"),
    path.join(SOURCES, "AVVideoComposition+CustomCompositor9.m"),
    path.join(SOURCES, "RevenantCompositing9.m"),
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "AVFoundation",
                   "-framework", "CoreMedia", "-framework", "CoreVideo", "-framework", "CoreGraphics"}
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

local function run(program, arguments)
    return lines_of(os.iorunv(program, arguments))
end

local function value_of(lines, prefix)
    for _, line in ipairs(lines) do
        local value = string.match(line, "^" .. prefix .. "([%d%.%-]+)$")
        if value then
            return tonumber(value)
        end
    end
    return nil
end

local function count_of(lines, pattern)
    local count = 0
    for _, line in ipairs(lines) do
        if string.match(line, pattern) then
            count = count + 1
        end
    end
    return count
end

function main()
    local work = workspace.fresh("avfoundation-compositing-export")
    local oracle = build(work, "oracle_export", {MAIN})
    local backport = build(work, "backport_export", table.join({MAIN}, COMPOSITING))
    local input = path.join(work, "input.mov")
    local generated = run(oracle, {"generate", input})
    local source = value_of(generated, "source first%-frame mean ")
    assert(source, "the test media was not generated:\n  " .. table.concat(generated, "\n  "))

    local reference = run(oracle, {"export", input, path.join(work, "oracle.mov")})
    local candidate = run(backport, {"export", input, path.join(work, "backport.mov")})

    local requests = count_of(reference, "^request at ")
    assert(requests > 0, "the macOS export called the compositor no time:\n  " .. table.concat(reference, "\n  "))
    local samples = count_of(reference, "^frame %d+ at ")
    assert(samples > 0, "the macOS export wrote no sample")

    local differing = {}
    local function compared(line)
        return line and not string.match(line, "^output first%-frame mean ")
    end
    for index = 1, math.max(#reference, #candidate) do
        if compared(reference[index]) and reference[index] ~= candidate[index] then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, tostring(reference[index]), tostring(candidate[index])))
        end
    end
    assert(#differing == 0, "the backport export differs from the AVFoundation export:\n  " .. table.concat(differing, "\n  "))

    for name, lines in pairs({macOS = reference, backport = candidate}) do
        local decoded = value_of(lines, "output first%-frame mean ")
        assert(decoded, name .. " export decoded no first frame")
        assert(math.abs(decoded - (255 - source)) < 12, string.format("the %s export frame is not the inverse of the source (mean %.1f, source mean %.1f)", name, decoded, source))
    end

    os.tryrm(work)
    print(string.format("AVFOUNDATION_COMPOSITING_EXPORT_TEST passed (%d compositor requests and %d output samples agree with the AVFoundation export; its frames are the inverse of the source)", requests, samples))
end
