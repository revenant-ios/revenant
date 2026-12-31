local dyld = import("revenant.apple.dyld", {anonymous = true})
local stubs = import("revenant.apple.sdkstubs", {anonymous = true})

local LIBSYSTEM = "/usr/lib/libSystem.B.dylib"
local CXX_RUNTIME = {["/usr/lib/libc++.1.dylib"] = true, ["/usr/lib/libc++abi.dylib"] = true}

local function private(name)
    return name:startswith("_Revenant") or name:startswith("_revenant_") or name:startswith("_OBJC_CLASS_$_Revenant") or name:startswith("_OBJC_METACLASS_$_Revenant")
end

local function of_cxx_runtime(installs)
    for _, install in ipairs(installs) do
        if not CXX_RUNTIME[install] then
            return false
        end
    end
    return true
end

local function visible(objects)
    local names = {}
    for line in os.iorunv("nm", table.join({"-gUm"}, objects)):gmatch("[^\n]+") do
        if line:find(" external ", 1, true) and not line:find("private external", 1, true) then
            table.insert(names, line:match("(%S+)$"))
        end
    end
    return names
end

function write(target, installs)
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local owners = dyld.sdk_owners(toolchain:config("sdkdir"))
    local exported, strays = {}, {}
    for _, name in ipairs(visible(target:objectfiles())) do
        local found = owners[name]
        local provided = private(name)
        for _, install in ipairs(found or {}) do
            provided = provided or table.contains(installs, stubs.in_libsystem(install) and LIBSYSTEM or install)
        end
        if provided then
            exported[name] = true
        elseif found and not of_cxx_runtime(found) then
            strays[name .. " (" .. table.concat(found, ", ") .. ")"] = true
        end
    end
    assert(table.empty(strays), "%s defines names of libraries that frameworks/Backports/tools/gateway_list.lua does not say it provides: %s",
           target:name(), table.concat(table.orderkeys(strays), "; "))
    local file = path.join(target:autogendir(), "exported.txt")
    io.writefile(file, table.concat(table.orderkeys(exported), "\n") .. "\n")
    return file
end
