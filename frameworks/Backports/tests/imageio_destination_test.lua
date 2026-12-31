local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local GRAPHICS = path.join(BACKPORTS, "src", "Graphics")
local MAIN = path.join(TESTS, "Graphics", "imageio_destination_main.m")
local SOURCES = {
    path.join(GRAPHICS, "ImageIOMetadata7.m"),
    path.join(GRAPHICS, "ImageIOMetadataXMP7.m"),
    path.join(GRAPHICS, "ImageIODestinationMetadata7.m"),
    path.join(GRAPHICS, "ImageIONames70.m"),
}

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function build(work, name, sources, extra)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", path.join(TESTS, "Graphics"), "-framework", "Foundation", "-framework", "ImageIO", "-framework", "CoreGraphics"}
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
    local work = workspace.fresh("imageio-destination")
    local oracle = lines_of(os.iorunv(build(work, "oracle_destination", {MAIN}, {}), {}))
    assert(#oracle > 0, "the macOS destination run printed nothing")
    local backport = lines_of(os.iorunv(build(work, "backport_destination", table.join({MAIN}, SOURCES), {"-DREVENANT_GATEWAY", "-I", path.join(BACKPORTS, "src")}), {}))

    local known = "copied exif ColorSpace = 1"
    local extra = 0
    local kept = {}
    for _, line in ipairs(backport) do
        if line == known then
            extra = extra + 1
        else
            table.insert(kept, line)
        end
    end
    assert(extra == 1, "expected the one known ColorSpace line from AddImageFromSource, found " .. extra)
    for _, line in ipairs(oracle) do
        assert(line ~= known, "macOS CopyImageSource is expected not to add ColorSpace")
    end
    backport = kept

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the destination answers differ from ImageIO:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("IMAGEIO_DESTINATION_TEST passed (%d lines agree with the ImageIO framework)", #oracle))
end
