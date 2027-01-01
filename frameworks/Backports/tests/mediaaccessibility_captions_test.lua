local exclusive = import("revenant.exclusive", {anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local TESTS = path.absolute(os.scriptdir())
local BACKPORTS = path.absolute(path.join(TESTS, ".."))
local MAIN = path.join(TESTS, "MediaAccessibility", "captions_main.m")
local EXPECTED = path.join(TESTS, "MediaAccessibility", "expected_backport.txt")
local SOURCE = path.join(BACKPORTS, "src", "MediaAccessibility", "RevenantMediaAccessibilityCaptions.m")
local PREFERENCES = "com.revenant.mediaaccessibility"
local FONT_NAMES = path.join(TESTS, "MediaAccessibility", "ios6_font_names.txt")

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

local function check_fonts(lines)
    local known = {}
    for name in string.gmatch(io.readfile(FONT_NAMES), "([^\n]+)") do
        known[name] = true
    end
    local missing = {}
    for _, line in ipairs(lines) do
        local name = string.match(line, "^font %d+ (%S+) behavior %d+$")
        if name and not known[name] then
            table.insert(missing, name)
        end
    end
    assert(#missing == 0, "the font names are not in the iOS 6.1.3 firmware: " .. table.concat(missing, ", "))
end

local function compare(program)
    local backport = lines_of(os.iorunv(program, {}))
    local expected = lines_of(io.readfile(EXPECTED))
    check_fonts(backport)
    local differing = {}
    for index, line in ipairs(expected) do
        if backport[index] ~= line then
            table.insert(differing, string.format("line %d\n    simulator: %s\n    backport:  %s", index, line, tostring(backport[index])))
        end
    end
    assert(#backport == #expected and #differing == 0, "the caption appearance differs from the recorded answers:\n  " .. table.concat(differing, "\n  "))
    return #expected
end

function main()
    local work = workspace.fresh("mediaaccessibility-captions")
    local program = path.join(work, "captions")
    os.vrunv(clang(), {"-O1", "-fobjc-arc", "-w", "-isysroot", macos_sdk(), "-framework", "Foundation", "-framework", "CoreGraphics",
        "-framework", "CoreText", "-framework", "MediaAccessibility", MAIN, SOURCE, "-o", program})
    local count = 0
    local failure = nil
    local leftover = nil
    exclusive.run(path.join(workspace.home(), "mediaaccessibility-captions.lock"), "the caption preferences and notifications", function ()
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
        leftover = domain_contents()
    end)
    os.tryrm(work)
    if failure then
        raise("%s", failure)
    end
    assert(leftover == "{}" or leftover == "", "the preference domain " .. PREFERENCES .. " keeps values after the suite: " .. leftover)
    print(string.format("MEDIAACCESSIBILITY_CAPTIONS_TEST passed (%d lines agree with the recorded answers; the domain is empty)", count))
end
