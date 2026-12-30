local SOURCES = path.join(os.scriptdir(), "src")
local WARNINGS = {"-Wall", "-Wextra", "-Werror"}

local function host_program(name, files)
    target(name)
        set_kind("binary")
        set_default(false)
        set_plat("macosx")
        set_arch(os.arch())
        set_languages("c11")
        add_cflags(WARNINGS)
        add_includedirs(SOURCES)
        add_files(files)
end

if is_plat("iphoneos") then
    target("revenant-reexport")
        set_kind("binary")
        set_default(false)
        add_rules("revenant::daemon")
        set_languages("c11")
        add_cflags(WARNINGS)
        add_files("src/reexport.c", "src/support.c")
    target_end()

    local SHIMS = {Foundation = "FoundationBackports", UIKit = "UIKitBackports"}
    local component = get_config("component") or ""
    if component ~= "Swift" then
        for framework, library in pairs(SHIMS) do
            target(framework .. "Gateway")
                set_kind("shared")
                set_default(false)
                add_rules("revenant::apple-ios")
                set_languages("c11")
                add_files("src/shim/empty.c")
                add_deps(library, {inherit = false})
                after_load(function (target)
                    target:add("shflags", "-install_name", "/usr/lib/revenant/lib" .. framework .. "Gateway.dylib",
                               "-Wl,-reexport_library," .. path.absolute(target:dep(library):targetfile()), {force = true})
                end)
                after_build(function (target)
                    local loaded = os.iorunv("otool", {"-l", target:targetfile()})
                    local installed = os.iorunv("otool", {"-D", target:dep(library):targetfile()}):trim():split("\n")[2]
                    if not loaded:find("LC_REEXPORT_DYLIB%s+cmdsize %d+%s+name " .. installed:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) then
                        raise("%s does not carry LC_REEXPORT_DYLIB for %s, only a plain load (or none)", target:targetfile(), installed)
                    end
                end)
            target_end()
        end
    end
end

if not is_plat("iphoneos") then
    host_program("reexport-host", {"src/reexport.c", "src/support.c"})
    target_end()

    target("gateway_reexport")
        set_kind("phony")
        set_default(false)
        add_deps("reexport-host")
        for _, release in ipairs({"6.0", "6.1.3"}) do
            add_tests(release)
        end
        on_test(function (target, opt)
            local check = import("reexport_test", {rootdir = path.join(os.scriptdir(), "tests"), anonymous = true})
            return check.passes(target, path.filename(opt.name))
        end)
    target_end()
end
