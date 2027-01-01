import("core.project.config")
import("core.project.project")
local sdks = import("revenant.apple.sdk", {anonymous = true})
local layout = import("revenant.apple.device_layout", {anonymous = true})
-- The arm64 slice of an alias class, and of a class that subclasses it, must link with the pinned ld64.
-- REVENANT_ALIAS_LINKAGE sets _OBJC_CLASS_$_X and _OBJC_METACLASS_$_X to the Revenant classes. A subclass names
-- _OBJC_METACLASS_$_X as its metaclass's superclass, so without the metaclass alias it does not link; with it,
-- ld64 956.6 without objc-alias-atom.patch asserts (classROAtom != NULL) in its objc pass, which read the fields of
-- the zero-size alias atom instead of the atom it names.
-- This links the real NSUnit, NSDimension (both alias classes) and NSUnitTemperature (a subclass of NSDimension),
-- and RevenantDispatchClasses.m, the object that asserted first, with the ld64 that the current recipe builds.
local backports = path.absolute(path.join(os.scriptdir(), ".."))
local workspace = import("revenant.workspace", {anonymous = true})

-- The folder this run writes its objects into: a folder of its own, so two runs in one worktree never
-- remove each other's objects. Made by workspace.fresh, which gives a new name on every call.
function scratch_folder()
    return workspace.fresh("backports-alias-metaclass")
end
local SOURCES = {"src/Foundation/NSUnit.m", "src/Foundation/NSDimension.m", "src/Foundation/NSUnitTemperature.m",
                 "src/libSystem/RevenantDispatchClasses.m"}
local SUBCLASS_NEEDS = {"_OBJC_METACLASS_$_NSDimension", "_OBJC_METACLASS_$_NSUnit"}

function main()
    config.load()
    local function installed(name)
        return assert(project.required_package(name), "the project requires no package " .. name):installdir()
    end
    local ld64 = path.join(installed("ld64"), "bin", "ld")
    local clang = path.join(installed("llvm"), "bin", "clang")
    local sdk = sdks.folder(installed("iphoneos-sdk"), sdks.apple_sdk_release())
    local folder = scratch_folder()

    local objects, defined = {}, {}
    for _, source in ipairs(SOURCES) do
        local object = path.join(folder, path.basename(source) .. ".o")
        os.vrunv(clang, {"-target", "arm64-apple-ios7.0", "-miphoneos-version-min=7.0", "-isysroot", sdk, "-fobjc-arc", "-c", path.join(backports, source), "-o", object})
        table.insert(objects, object)
        for _, line in ipairs(os.iorunv("nm", {"-g", "-U", object}):split("\n", {plain = true})) do
            local name = line:match("%s(_%S+)$")
            if name then
                defined[name] = true
            end
        end
    end
    for _, name in ipairs(SUBCLASS_NEEDS) do
        assert(defined[name], "the arm64 objects do not define " .. name .. ", which NSUnitTemperature's metaclass needs: the metaclass alias is missing")
    end

    -- What the rest of libSystemBackports and Foundation define stays undefined here, so the objc pass runs on these
    -- objects alone; the metaclasses these objects define as aliases are never left undefined.
    local undefined = {}
    for _, object in ipairs(objects) do
        for _, name in ipairs(os.iorunv("nm", {"-u", object}):split("\n", {plain = true})) do
            if not defined[name] and (name:find("^_OBJC_CLASS_%$_") or name:find("^_objc_msgSendClass%$")) then
                table.insert(undefined, "-U")
                table.insert(undefined, name)
            end
        end
    end
    local library = path.join(folder, "libalias.dylib")
    local log = path.join(folder, "ld.log")
    local status = os.execv(ld64, table.join({"-dynamic", "-dylib", "-arch", "arm64", "-syslibroot", sdk,
                                              "-platform_version", "ios", "7.0.0", "26.2",
                                              "-install_name", layout.lib_root() .. "/alias-metaclass.dylib",
                                              "-lSystem", "-lobjc", "-framework", "Foundation"},
                                             undefined, {"-o", library}, objects), {try = true, stdout = log, stderr = log})
    assert(status == 0 and os.isfile(library), "ld64 did not link the arm64 alias classes and their subclass (exit " .. tostring(status) .. "):\n" .. (io.readfile(log) or ""))
    local exported = os.iorunv("nm", {"-g", "-U", library})
    for _, name in ipairs(SUBCLASS_NEEDS) do
        assert(exported:find(name, 1, true), "the linked library does not export " .. name)
    end
    os.tryrm(folder)
    print("alias metaclass arm64: NSUnit and NSDimension link with their metaclass aliases, and their subclass NSUnitTemperature links with them")
end
