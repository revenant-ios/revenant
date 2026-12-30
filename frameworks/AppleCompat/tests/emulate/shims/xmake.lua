set_project("emulateshims")
set_version("0.0.1")
local REVENANT = path.absolute(os.getenv("REVENANT_REPO") or path.join(os.scriptdir(), "../../../../.."))
set_config("apple_minimum", "6.1.3")
set_config("emulate", true)
includes(path.join(REVENANT, "pin.lua"))
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")

if toolchain_ready() then
    local PROGRAMS = {
        ["at-race"] = {source = toolchain_path("tests", "addon", "compat", "at-race.c"), shims = {"openat", "fstatat", "unlinkat"}},
        ["named"] = {source = toolchain_path("tests", "addon", "compat", "named.c"),
                     shims = {"clock_gettime", "openat", "fstatat", "unlinkat", "fdopendir", "linkat", "mkdirat", "renameat", "renamex_np", "fclonefileat",
                              "CCRandomGenerateBytes", "sysdir_start_search_path_enumeration", "sysdir_get_next_search_path_enumeration"}},
        ["pinned-path"] = {source = "pinned-path.c", shims = {"openat", "linkat"}}
    }
    for name, program in pairs(PROGRAMS) do
        target(name)
            add_rules("revenant::daemon")
            add_files(program.source)
            for _, shim in ipairs(program.shims) do
                add_files(path.join(REVENANT, "frameworks", "AppleCompat", "src", "apple-compat", "src", shim .. ".c"))
            end
            set_values("revenant.version", "1.0")
            set_values("revenant.control", "control-" .. name)
    end
end
