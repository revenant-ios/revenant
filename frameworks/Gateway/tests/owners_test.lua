local dyld = import("revenant.apple.dyld", {anonymous = true})
local firmware = import("revenant.apple.firmware", {anonymous = true})

function passes(target, release)
    local tools = path.join(os.projectdir(), "frameworks", "Backports", "tools")
    local rows = import("library_list", {rootdir = tools, anonymous = true}).backports_libraries()
    local list = import("gateway_list", {rootdir = tools, anonymous = true})
    local libraries = dyld.load(firmware.cache_of("armv7", release)).libraries
    local problems = {}
    for _, owner in ipairs(list.backports_gateway_owners(list.backports_gateway_libraries(rows))) do
        if (libraries[owner.install] ~= nil) ~= owner.in_ios_6 then
            table.insert(problems, string.format("%s is %s iOS %s", owner.install, owner.in_ios_6 and "not in" or "in", release))
        end
        for _, install in ipairs(owner.moved_from) do
            if not libraries[install] then
                table.insert(problems, string.format("%s, from which names of %s moved, is not in iOS %s", install, owner.name, release))
            end
        end
    end
    assert(#problems == 0, table.concat(problems, "; "))
    return true
end
