local PREFIXES = {
    ["symbols"] = {""},
    ["weak-symbols"] = {""},
    ["weak-def-symbols"] = {""},
    ["objc-classes"] = {"_OBJC_CLASS_$_", "_OBJC_METACLASS_$_"},
    ["objc-ivars"] = {"_OBJC_IVAR_$_"},
    ["objc-eh-types"] = {"_OBJC_EHTYPE_$_"}
}

local function announced(sdk, install)
    local stubs = import("revenant.apple.sdkstubs", {anonymous = true})
    local files = {path.join(sdk, (install:gsub("%.dylib$", "")) .. ".tbd")}
    if stubs.in_libsystem(install) then
        files = table.join(files, os.files(path.join(sdk, "usr", "lib", "system", "*.tbd")))
    end
    local names = {}
    for _, file in ipairs(files) do
        for _, doc in ipairs(stubs.documents(io.readfile(file))) do
            for _, entry in ipairs(stubs.read(doc).exports) do
                for list, prefixes in pairs(PREFIXES) do
                    for _, symbol in ipairs(entry.lists[list]) do
                        for _, prefix in ipairs(prefixes) do
                            names[prefix .. symbol] = true
                        end
                    end
                end
            end
        end
    end
    return names
end

function write(target, install)
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local names = announced(toolchain:config("sdkdir"), install)
    local exported = {}
    for line in os.iorunv("nm", table.join({"-gUj"}, target:objectfiles())):gmatch("[^\n]+") do
        if names[line] then
            exported[line] = true
        end
    end
    local list = table.orderkeys(exported)
    assert(#list > 0, "%s: nothing in its sources is a name that %s has in the SDK", target:name(), install)
    local file = path.join(target:autogendir(), "exported.txt")
    io.writefile(file, table.concat(list, "\n") .. "\n")
    return file
end
