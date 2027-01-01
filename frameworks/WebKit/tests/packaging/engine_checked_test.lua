local TRIPLE = "armv7-apple-ios6.0"
local FRAMEWORK = {compatibility = "1.0.0"}

local MODES = [[
__attribute__((target("arm"))) static int in_arm(int x) { return x + 1; }
__attribute__((target("thumb"))) static int in_thumb(int x) { return x + 2; }
int (*table[])(int) = { in_arm, in_thumb };
]]

function failures(opt)
    local fixtures = import("fixtures", {rootdir = opt.addon, anonymous = true})
    local macho = import("apple.macho", {rootdir = opt.modules, anonymous = true})
    local stage = import("stage", {rootdir = path.join(os.projectdir(), "frameworks", "WebKit", "src", "modules"), anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    io.writefile(path.join(folder, "libSystem.tbd"), fixtures.system_stub())
    io.writefile(path.join(folder, "modes.c"), MODES)
    local built = fixtures.link(folder, opt.ld64, "Engine", TRIPLE, "modes.c", {"-dynamiclib", "-compatibility_version", "1.0.0"})
    local slots = fixtures.section_offset(folder, "Engine", "__DATA", "__data")
    local broken = fixtures.edited(built, path.join(folder, "Broken"), slots + 4, fixtures.slot(built, slots + 4) & ~1)
    local package = {dep = function () return {installdir = function () return path.directory(path.directory(opt.ldid)) end} end}

    local function finished(source, name, keep)
        local binary = path.join(folder, name)
        os.cp(source, binary)
        local refused = fixtures.refusal(function () stage.finish(package, {[binary] = FRAMEWORK}, {symbols = keep}) end)
        return binary, refused
    end

    for _, keep in ipairs({true, false}) do
        local kind = keep and "bundle" or "system"
        local _, refused = finished(broken, kind .. "-broken", keep)
        if not refused or not refused:find("Thumb function _in_thumb lacks bit 0", 1, true) then
            table.insert(found, "an engine framework with a code pointer of the wrong mode is refused when it is installed, " .. kind .. ": " .. tostring(refused))
        end
        local binary, unexpected = finished(built, kind, keep)
        if unexpected then
            table.insert(found, "a sound engine framework is installed, " .. kind .. ": " .. tostring(unexpected))
        else
            local _, checked = macho.interworking_problems(binary)
            if checked ~= (keep and 2 or 0) then
                table.insert(found, string.format("%s: %d of the 2 code pointers name a function once the framework is installed; the bundled engine keeps its symbols for the application's check and the system's drops them", kind, checked))
            end
        end
    end
    os.tryrm(folder)
    return found
end
