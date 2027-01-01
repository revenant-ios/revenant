local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "MediaAccessibility", "captions_main.m")
local EXPECTED = path.join(TESTS, "MediaAccessibility", "expected_simulator.txt")
local SOURCE = path.join(BACKPORTS, "src", "MediaAccessibility", "RevenantMediaAccessibilityCaptions.m")
local PREFERENCES = "com.revenant.mediaaccessibility"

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

local function domain_contents()
    local text = ""
    try {
        function ()
            text = os.iorunv("defaults", {"read", PREFERENCES})
        end,
        catch {
            function ()
                text = ""
            end
        }
    }
    return (text:gsub("%s", ""))
end

local function compare(program)
    local backport = lines_of(os.iorunv(program, {}))
    local expected = lines_of(io.readfile(EXPECTED))
    local differing = {}
    for index, line in ipairs(expected) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    simulator: %s\n    backport:  %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #expected and #differing == 0, "the caption appearance differs from the iOS simulator's framework:\n  " .. table.concat(differing, "\n  "))
    return #expected
end

function main()
    local work = workspace.fresh("mediaaccessibility-captions")
    local program = path.join(work, "captions")
    os.vrunv(clang(), {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "CoreGraphics",
        "-framework", "CoreText", "-framework", "MediaAccessibility", MAIN, SOURCE, "-o", program})
    local count = 0
    local failure = nil
    try {
        function ()
            count = compare(program)
        end,
        catch {
            function (errors)
                failure = errors or "the caption appearance check failed"
            end
        }
    }
    os.vrunv(program, {"clear"})
    local leftover = domain_contents()
    os.tryrm(work)
    if failure then
        raise("%s", failure)
    end
    assert(leftover == "{}" or leftover == "", "the preference domain " .. PREFERENCES .. " keeps values after the suite: " .. leftover)
    print(string.format("MEDIAACCESSIBILITY_CAPTIONS_TEST passed (%d lines agree with the iOS simulator's MediaAccessibility framework; the domain is empty)", count))
end
