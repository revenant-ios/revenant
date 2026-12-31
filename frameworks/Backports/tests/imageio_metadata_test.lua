local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local GRAPHICS = path.join(BACKPORTS, "src", "Graphics")
local MAIN = path.join(TESTS, "Graphics", "imageio_metadata_main.m")
local SOURCES = {
    path.join(GRAPHICS, "ImageIOMetadata7.m"),
    path.join(GRAPHICS, "ImageIOMetadataXMP7.m"),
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
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", path.join(TESTS, "Graphics"), "-framework", "Foundation"}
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
    local work = workspace.fresh("imageio-metadata")

    local oracle = lines_of(os.iorunv(build(work, "oracle_metadata", {MAIN}, {"-framework", "ImageIO"}), {}))
    assert(#oracle > 0, "the macOS metadata run printed nothing")

    local sources = table.join({MAIN}, SOURCES)
    local backport = lines_of(os.iorunv(build(work, "backport_metadata", sources, {"-DREVENANT_GATEWAY", "-I", path.join(BACKPORTS, "src")}), {}))

    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #oracle and #differing == 0, "the metadata differs from the ImageIO framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("IMAGEIO_METADATA_TEST passed (%d lines agree with the ImageIO framework)", #oracle))
end
