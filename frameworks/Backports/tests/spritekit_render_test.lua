local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local MAIN = path.join(TESTS, "SpriteKit", "render_main.m")
local BUILDER = path.join(SPRITEKIT, "SKRender8.m")
local RASTER = path.join(SPRITEKIT, "SKRaster8.m")
local CAMERA = path.join(SPRITEKIT, "SKCamera8.m")
local TRANSFORM = path.join(SPRITEKIT, "SKNodeTransform8.m")

local TOLERANCE = 2
local NEGATIVE = "negative control"
local NEGATIVE_MAXIMUM = 200
local NEGATIVE_MEAN = 20
local LIMITS = {
    {prefix = "label", maximum = 255, mean = 5},
    {prefix = "shape glow", maximum = 255, mean = 3},
    {prefix = "shape", maximum = 100, mean = 1},
    {prefix = "camera aspect fit", maximum = 255, mean = 0.01},
    {prefix = "crop label", maximum = 255, mean = 1},
    {prefix = "crop shape", maximum = 255, mean = 1},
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
    local work = workspace.fresh("spritekit-render")
    local program = path.join(work, "render_test")
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-I", SPRITEKIT, "-DREVENANT_HOST_BUILD",
                   "-framework", "Foundation", "-framework", "AppKit", "-framework", "Metal", "-framework", "CoreGraphics", "-framework", "CoreText", "-framework", "SpriteKit"}
    os.vrunv(clang(), table.join(flags, {MAIN, BUILDER, RASTER, CAMERA, TRANSFORM, "-o", program}))
    local output = os.iorunv(program, {})
    local reported = {}
    local failures = {}
    local negatives = 0
    for _, line in ipairs(lines_of(output)) do
        local upload, oversize = string.match(line, "^UPLOAD (.-) runs %d+ oversize (%d+)$")
        if upload ~= nil and tonumber(oversize) > 0 then
            table.insert(failures, string.format("%s: %s texture runs are over the GL limit", upload, oversize))
        end
        local label, maximum, mean = string.match(line, "^RENDER (.-) max (%d+) mean ([%d.]+) ")
        if label ~= nil then
            maximum, mean = tonumber(maximum), tonumber(mean)
            if string.sub(label, 1, #NEGATIVE) == NEGATIVE then
                negatives = negatives + 1
                if maximum < NEGATIVE_MAXIMUM or mean < NEGATIVE_MEAN then
                    table.insert(failures, string.format("%s: the control did not differ (largest %d, mean %.3f)", label, maximum, mean))
                end
            else
                table.insert(reported, label)
                local limits = {maximum = TOLERANCE, mean = TOLERANCE}
                for _, rule in ipairs(LIMITS) do
                    if string.sub(label, 1, #rule.prefix) == rule.prefix then
                        limits = rule
                        break
                    end
                end
                if maximum > limits.maximum then
                    table.insert(failures, string.format("%s: largest difference %d, limit %d", label, maximum, limits.maximum))
                end
                if mean > limits.mean then
                    table.insert(failures, string.format("%s: mean difference %.3f, limit %.3f", label, mean, limits.mean))
                end
            end
        end
    end
    assert(#reported > 0, "the render comparison reported no scenes:\n" .. output)
    assert(negatives > 0, "the render comparison ran no negative control:\n" .. output)
    assert(#failures == 0, "the batches differ from the SpriteKit renderer:\n  " .. table.concat(failures, "\n  "))
    os.tryrm(work)
    print(string.format("SPRITEKIT_RENDER_TEST passed (%d scenes agree with the SpriteKit renderer within %d levels; labels, shapes and glow within their measured limits; %d negative control differs as it must)", #reported, TOLERANCE, negatives))
end
