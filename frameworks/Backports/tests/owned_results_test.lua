local jobs = import("async.runjobs")
local aliases = import("host_alias", {rootdir = path.join(os.scriptdir(), "..", "tools"), anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local sources = path.absolute(path.join(os.scriptdir(), "..", "src"))

local function declared_as_apple(file, names)
    local lines = {'#include "' .. file .. '"'}
    for _, name in ipairs(names) do
        table.insert(lines, "#line 1 \"" .. name .. "\"")
        table.insert(lines, "__typeof__(&" .. name .. ") revenant_checked_" .. name .. " = &__revenant_fb_" .. name .. ";")
    end
    return table.concat(lines, "\n") .. "\n"
end

local function unowned(file, sdk, folder)
    local names = aliases.defined({file})
    if #names == 0 then
        return {}
    end
    local probe = path.join(folder, (path.relative(file, sources):gsub("/", "_")))
    io.writefile(probe, declared_as_apple(file, names))
    local log = probe .. ".log"
    os.execv("xcrun", {"clang", "-fsyntax-only", "-ferror-limit=0", "-fobjc-arc", "-w", "-Werror=incompatible-function-pointer-types",
                       "-target", "armv7-apple-ios6.0", "-isysroot", sdk, "-I" .. sources, "-I" .. path.join(sources, "Release"), "-I" .. path.join(sources, "Foundation"),
                       "-I" .. path.directory(file), probe}, {try = true, stdout = log, stderr = log})
    local found = {}
    for line in io.readfile(log):gmatch("[^\n]+") do
        local name, message = line:match("^([%w_]+):1:%d+: error: (.*)$")
        if not name and line:find("error:", 1, true) then
            raise("%s does not compile against the iOS SDK: %s", file, line)
        end
        if name and message:find("__attribute__((ns_returns_retained))') with", 1, true) then
            table.insert(found, path.relative(file, sources) .. ": " .. name)
        end
    end
    return found
end

function main()
    local sdk = workspace.sdk()
    local folder = workspace.fresh("owned-results")
    os.mkdir(folder)
    local files = table.join(os.files(path.join(sources, "**.m")), os.files(path.join(sources, "**.mm")))
    local found = {}
    jobs("owned-results", function (index)
        table.join2(found, unowned(files[index], sdk, folder))
    end, {total = #files, comax = os.default_njob()})
    table.sort(found)
    assert(#found == 0, "Apple hands the caller of these functions an owned object, their definition lacks BACKPORT_RETAINED:\n" .. table.concat(found, "\n"))
end
