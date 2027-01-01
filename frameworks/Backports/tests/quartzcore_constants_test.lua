local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "QuartzCore", "renderer_constant_main.m")
local TABLE = path.join(BACKPORTS, "tools", "constant-values.txt")

local function clang()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--find", "clang"}):trim()
end

local function macos_sdk()
    return os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
end

local function recorded(name)
    for line in string.gmatch(io.readfile(TABLE), "([^\n]*)\n") do
        local symbol, hex = line:match("^(%S+)\t(%x+)$")
        if symbol == name then
            return (hex:gsub("%x%x", function (pair)
                return string.char(tonumber(pair, 16))
            end))
        end
    end
    return nil
end

function main()
    local work = workspace.fresh("quartzcore-constants")
    local program = path.join(work, "renderer_constant")
    os.vrunv(clang(), {"-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "QuartzCore", MAIN, "-o", program})
    local macos = os.iorunv(program, {}):trim()
    local table_value = recorded("kCARendererColorSpace")
    assert(table_value ~= nil, "constant-values.txt has no row for kCARendererColorSpace")
    assert(macos ~= "", "the macOS QuartzCore run printed no value for kCARendererColorSpace")
    assert(table_value == macos, string.format("the recorded kCARendererColorSpace is %q, the QuartzCore framework has %q", table_value, macos))
    os.tryrm(work)
    print(string.format("QUARTZCORE_CONSTANTS_TEST passed (kCARendererColorSpace = %s, as the QuartzCore framework has it)", macos))
end
