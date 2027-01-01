local SRC = path.absolute(path.join(os.scriptdir(), "..", "src"))
local ROOT = path.normalize(path.absolute(path.join(os.scriptdir(), "..", "..", "..")))
local FLAGS = {"-Os", "-g0", "-Wall", "-Wno-unguarded-availability-new", "-Wno-unguarded-availability", "-fmacro-prefix-map=" .. ROOT .. "/="}
local OBJC_FLAGS = table.join(FLAGS, {"-fobjc-arc", "-Werror=objc-missing-property-synthesis"})
local RELEASE_USERS = {System = true, Foundation = true, UIKit = true}

function backports_short_name(library)
    return (library.name:gsub("Backports$", ""))
end

local function sources(library)
    local found = {path.join(SRC, "attach.c"), path.join(SRC, "setup.c")}
    for _, suffix in ipairs({"m", "mm", "cpp", "c"}) do
        table.join2(found, os.files(path.join(SRC, library.folder, "*." .. suffix)))
    end
    return found
end

rule("backports.library")
    on_load(function (target)
        local layout = import("revenant.apple.device_layout", {anonymous = true})
        target:add("shflags", "-install_name", layout.lib(target:values("backports.package")) .. "/lib" .. target:name() .. ".dylib", {force = true})
        target:add("defines", "REVENANT_WEBKIT_ENGINE_ROOT=\"" .. layout.lib("webkit-engine") .. "\"")
    end)
    on_config(function (target)
        if target:values("backports.library") == "System" then
            local compat = target:pkg("apple-compat"):installdir()
            target:add("includedirs", path.join(compat, "include"), path.join(compat, "share", "apple-compat", "process-wide"))
        end
    end)
rule_end()

rule("backports.private_cxx_runtime")
    before_build(function (target)
        local boringssl = target:pkg("boringssl")
        assert(boringssl, "target(%s) has no boringssl package attached, it requires %s", target:name(), table.concat(table.wrap(target:get("packages")), ", "))
        target:add("cflags", "-I" .. boringssl:installdir() .. "/include")
        local listed = path.join(boringssl:installdir(), "share", "revenant", "runtime-archives")
        if not os.isfile(listed) then
            raise("%s is missing: the BoringSSL package did not record the C++ runtime archives it needs", listed)
        end
        for archive in io.readfile(listed):gmatch("[^\n]+") do
            target:add("shflags", "-Wl,-load_hidden," .. archive, {force = true})
        end
    end)
    after_build(function (target)
        import("library_checks", {rootdir = path.join(os.projectdir(), "frameworks", "Backports", "tools"), anonymous = true}).hides_its_cxx_runtime(target:targetfile())
    end)
rule_end()

function backports_library_target(library, set)
    local name = backports_short_name(library)
    set_kind("shared")
    add_rules("revenant::apple-ios", "backports.library")
    if name == "TLS" then
        add_rules("backports.private_cxx_runtime")
    end
    set_values("backports.library", name)
    set_values("backports.package", set.package)
    set_optimize("smallest")
    set_symbols("none")
    add_cflags(FLAGS, "-fvisibility=hidden")
    add_mflags(OBJC_FLAGS)
    add_mxxflags(OBJC_FLAGS, "-fno-rtti", "-fvisibility-inlines-hidden")
    add_defines("REVENANT_SETUP_PHASES")
    if name == "Vision" then
        add_cxxflags("-std=c++20", "-fvisibility-inlines-hidden")
    end
    if name == "MLCompute" then
        add_files(path.join(SRC, "MLCompute", "ggml", "ggml-libcxx.cpp"))
        add_cxxflags("-std=c++17", "-fno-exceptions", "-fno-rtti", "-fvisibility=hidden", "-fvisibility-inlines-hidden")
    end
    add_files(set.sources or sources(library))
    if name == "Security" then
        add_files(path.join(SRC, "Security", "SecureTransport", "*.m"))
    end
    if name == "VisionKit" then
        add_files(path.join(SRC, "Vision", "VNRectangleDetector.c"))
        add_includedirs(path.join(SRC, "Vision"))
    end
    add_syslinks("objc")
    if name ~= "Vision" and (#os.files(path.join(SRC, library.folder, "*.mm")) > 0 or #os.files(path.join(SRC, library.folder, "*.cpp")) > 0) then
        add_syslinks("c++")
    end
    if RELEASE_USERS[name] then
        add_deps("RevenantRelease")
    end
    for _, needed in ipairs(set.libraries or library.libraries) do
        if needed:endswith("Backports") then
            add_deps((needed:gsub("Backports$", set.suffix)))
        else
            add_syslinks(needed)
        end
    end
    for _, framework in ipairs(set.frameworks or library.frameworks) do
        add_shflags("-Wl,-weak_framework," .. framework, {force = true})
    end
    for _, archive in ipairs(library.archives) do
        if backports_is_target(archive) then
            add_deps(archive)
        elseif name == "TLS" and archive == "boringssl" then
            add_packages(archive, {links = {"ssl", "crypto"}})
        else
            add_packages(archive)
        end
    end
    for _, link in ipairs(library.system) do
        add_syslinks(link)
    end
    add_shflags("-Wl,-no_encryption", "-Wl,-rename_section,__DATA,__objc_catlist,__DATA,__port_catlist", {force = true})
end
