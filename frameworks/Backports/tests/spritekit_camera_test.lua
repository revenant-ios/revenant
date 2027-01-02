local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local MAIN = path.join(TESTS, "SpriteKit", "camera_main.m")
local SOURCES = {
    path.join(SPRITEKIT, "SKCamera8.m"),
    path.join(SPRITEKIT, "SKNodeTransform8.m"),
}

local BOUNDARY_TOLERANCE = 0.07
local NUMBER_TOLERANCE = 0.001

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

local function build(work, name, extra, sources)
    local output = path.join(work, name)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SPRITEKIT, "-framework", "Foundation", "-framework", "AppKit", "-framework", "SpriteKit"}
    os.vrunv(clang(), table.join(flags, extra, sources, {"-o", output}))
    return output
end

function main()
    local work = workspace.fresh("spritekit-camera")
    local oracle = lines_of(os.iorunv(build(work, "oracle_camera", {}, {MAIN}), {}))
    local backport = lines_of(os.iorunv(build(work, "backport_camera", {"-DREVENANT_HOST_BUILD", "-DREVENANT_CAMERA_BACKPORT"}, table.join({MAIN}, SOURCES)), {}))
    assert(#oracle > 0, "the macOS camera lines printed nothing")

    local differing, counted, boundaries = {}, 0, {}
    for index, line in ipairs(oracle) do
        local other = backport[index] or ""
        local label, value = string.match(line, "^boundary (.-) (%-?[%d.]+)$")
        if label then
            local here = tonumber(string.match(other, "^boundary .- (%-?[%d.]+)$") or "nan")
            local there = tonumber(value)
            table.insert(boundaries, string.format("%s: framework %s, backport %s", label, value, tostring(here)))
            if math.abs(here - there) > BOUNDARY_TOLERANCE then
                table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, other))
            end
            counted = counted + 1
        elseif string.sub(line, 1, 8) == "convert " then
            local a = {string.match(line, "(%-?[%d.]+) (%-?[%d.]+) view (%-?[%d.]+) (%-?[%d.]+) back (%-?[%d.]+) (%-?[%d.]+)$")}
            local b = {string.match(other, "(%-?[%d.]+) (%-?[%d.]+) view (%-?[%d.]+) (%-?[%d.]+) back (%-?[%d.]+) (%-?[%d.]+)$")}
            local same = #a == 6 and #b == 6
            for k = 1, 6 do
                if not same or math.abs(tonumber(a[k]) - tonumber(b[k])) > NUMBER_TOLERANCE then
                    same = false
                end
            end
            if not same then
                table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, other))
            end
            counted = counted + 1
        elseif line ~= other then
            table.insert(differing, string.format("line %d\n    macOS:    %s\n    backport: %s", index, line, other))
        else
            counted = counted + 1
        end
    end
    assert(#backport == #oracle, string.format("the backport printed %d lines, the framework %d", #backport, #oracle))
    assert(#differing == 0, "the camera lines differ from the SpriteKit framework:\n  " .. table.concat(differing, "\n  "))

    os.tryrm(work)
    print(string.format("SPRITEKIT_CAMERA_TEST passed (%d lines agree with the SpriteKit framework; the visible edges differ by %s)", counted, table.concat(boundaries, "; ")))
end
