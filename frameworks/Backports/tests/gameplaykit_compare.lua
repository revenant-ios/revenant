local workspace = import("revenant.workspace", {anonymous = true})
local ROOT = path.absolute(path.join(os.scriptdir(), "..", "..", ".."))
local SOURCES = path.join(ROOT, "frameworks", "Backports", "src", "GameplayKit")
local TESTS = path.join(ROOT, "frameworks", "Backports", "tests", "GameplayKit")
local HOST_NAMES = path.join(TESTS, "host_names.h")
local FRAMEWORKS = {"-framework", "Foundation", "-framework", "GameplayKit", "-framework", "SpriteKit", "-framework", "SceneKit"}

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

local function class_names()
    local names = {}
    for _, file in ipairs(os.files(path.join(SOURCES, "*.m"))) do
        for line in io.lines(file) do
            local name = line:match("^@implementation ([%w_]+)%s*[%({]?%s*$")
            if name and name ~= "NSArray" and name:sub(1, 8) ~= "Revenant" then
                names[name] = true
            end
        end
    end
    return names
end

local function check_host_names()
    local text = io.readfile(HOST_NAMES)
    local missing = {}
    for name in pairs(class_names()) do
        if not text:find("#define " .. name .. " Revenant" .. name .. "\n", 1, true) then
            table.insert(missing, name)
        end
    end
    table.sort(missing)
    assert(#missing == 0, "host_names.h does not rename these classes, so a host build would define them twice: " .. table.concat(missing, ", "))
end

local function build(output, sources, extra)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk()}
    os.vrunv(clang(), table.join(flags, extra, sources, {"-o", output}))
    return output
end

local function implementation_sources()
    local sources = {}
    for _, file in ipairs(os.files(path.join(SOURCES, "*.m"))) do
        table.insert(sources, file)
    end
    table.sort(sources)
    return sources
end

local function run(program)
    return lines_of(os.iorunv(program, {}))
end

function compare(name, main, known)
    check_host_names()
    local work = workspace.fresh("gameplaykit-" .. name)
    local oracle = run(build(path.join(work, "oracle"), {main}, table.join(FRAMEWORKS)))
    local sources = table.join({main}, implementation_sources())
    local backport = run(build(path.join(work, "backport"), sources,
        table.join({"-DREVENANT_HOST_BUILD", "-include", HOST_NAMES, "-I", SOURCES}, FRAMEWORKS)))
    assert(#oracle > 0, name .. ": the macOS framework printed nothing")
    assert(#backport == #oracle, string.format("%s: %d lines from the backport, %d from the framework", name, #backport, #oracle))
    local differing = {}
    for index, line in ipairs(oracle) do
        if backport[index] ~= line then
            table.insert(differing, {macos = line, backport = backport[index]})
        end
    end
    local expected = known or {}
    assert(#differing == #expected, string.format("%s: %d lines differ, %d are known", name, #differing, #expected))
    for index, pair in ipairs(expected) do
        local found = differing[index]
        assert(found and found.macos == pair[1] and found.backport == pair[2],
            string.format("%s: an unexpected difference\n  macOS:    %s\n  backport: %s", name, found and found.macos or "-", found and found.backport or "-"))
    end
    os.tryrm(work)
    print(string.format("GAMEPLAYKIT_%s_TEST passed (%d lines agree, %d known differences)", name:upper(), #oracle - #expected, #expected))
end
