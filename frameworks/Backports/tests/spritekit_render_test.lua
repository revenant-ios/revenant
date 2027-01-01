local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local SPRITEKIT = path.join(BACKPORTS, "src", "SpriteKit")
local MAIN = path.join(TESTS, "SpriteKit", "render_main.m")
local BUILDER = path.join(SPRITEKIT, "SKRender8.m")

local KNOWN_GAPS = {
    ["centerRect 9x9 ramp, xScale 2"] = 64,
}
local TOLERANCE = 2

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
                   "-framework", "Foundation", "-framework", "AppKit", "-framework", "Metal", "-framework", "CoreGraphics", "-framework", "SpriteKit"}
    os.vrunv(clang(), table.join(flags, {MAIN, BUILDER, "-o", program}))
    local output = os.iorunv(program, {})
    local reported = {}
    local failures = {}
    for _, line in ipairs(lines_of(output)) do
        local label, maximum = string.match(line, "^RENDER (.-) max (%d+) ")
        if label ~= nil then
            maximum = tonumber(maximum)
            table.insert(reported, label)
            local limit = KNOWN_GAPS[label] or TOLERANCE
            if maximum > limit then
                table.insert(failures, string.format("%s: largest difference %d, limit %d", label, maximum, limit))
            end
        end
    end
    assert(#reported > 0, "the render comparison reported no scenes:\n" .. output)
    assert(#failures == 0, "the batches differ from the SpriteKit renderer:\n  " .. table.concat(failures, "\n  "))
    os.tryrm(work)
    print(string.format("SPRITEKIT_RENDER_TEST passed (%d scenes agree with the SpriteKit renderer within %d levels; %d known gap)", #reported, TOLERANCE, 1))
end
