local workspace = import("revenant.workspace", {anonymous = true})
local ROOT = path.absolute(path.join(os.scriptdir(), "..", "..", ".."))
local SOURCES = path.join(ROOT, "frameworks", "Backports", "src", "ModelIO")
local TESTS = path.join(ROOT, "frameworks", "Backports", "tests", "ModelIO")
local HOST_NAMES = path.join(TESTS, "host_names.h")
local COMPILED = {"MDLCamera.m", "MDLLight.m"}
local FRAMEWORKS = {"-framework", "Foundation", "-framework", "ModelIO", "-framework", "CoreGraphics"}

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

local function check_host_names()
    local text = io.readfile(HOST_NAMES)
    for _, file in ipairs(COMPILED) do
        for line in io.lines(path.join(SOURCES, file)) do
            local name = line:match("^@implementation ([%w_]+)%s*[%({]?%s*$")
            if name and name:sub(1, 8) ~= "Revenant" then
                assert(text:find("#define " .. name .. " Revenant" .. name .. "\n", 1, true),
                    name .. " is compiled on the host, but host_names.h does not rename it")
            end
        end
    end
end

local function build(output, sources, extra)
    local flags = {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk()}
    os.vrunv(clang(), table.join(flags, extra, sources, {"-o", output}))
    return output
end

local function run(program)
    return lines_of(os.iorunv(program, {}))
end

function compare(name, main, known)
    check_host_names()
    local work = workspace.fresh("modelio-" .. name)
    local oracle = run(build(path.join(work, "oracle"), {main}, FRAMEWORKS))
    local sources = {main}
    for _, file in ipairs(COMPILED) do
        table.insert(sources, path.join(SOURCES, file))
    end
    local backport = run(build(path.join(work, "backport"), sources,
        table.join({"-DREVENANT_HOST_BUILD", "-include", HOST_NAMES}, FRAMEWORKS)))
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
    print(string.format("MODELIO_%s_TEST passed (%d lines agree, %d known differences)", name:upper(), #oracle - #expected, #expected))
end
