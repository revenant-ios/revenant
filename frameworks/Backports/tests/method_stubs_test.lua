local STUB = "^_revenant_stub_%d+$"
local REGISTER = "^_revenant_backports_register$"

local function symbols(library)
    local names = {}
    for line in os.iorunv("xcrun", {"nm", "-arch", "armv7", library}):gmatch("[^\n]+") do
        local name = line:match("(%S+)$")
        if name then
            table.insert(names, name)
        end
    end
    return names
end

function main()
    local folder = os.getenv("REVENANT_BACKPORT_LIBRARIES")
    assert(folder and folder ~= "", "REVENANT_BACKPORT_LIBRARIES names the folder of the built Backports libraries")
    local libraries = os.files(path.join(folder, "*.dylib"))
    assert(#libraries > 0, "no lib*Backports.dylib in " .. folder .. ": a check that reads nothing would pass")
    local found = {}
    for _, library in ipairs(libraries) do
        for _, name in ipairs(symbols(library)) do
            if name:find(STUB) or name:find(REGISTER) then
                table.insert(found, string.format("%s: %s", path.filename(library), name))
            end
        end
    end
    for _, line in ipairs(found) do
        print(line)
    end
    assert(#found == 0, string.format("method stubs: %d symbol(s) of an aborting method or its registration in %s; a written method must not be hidden by a stub", #found, folder))
    print(string.format("method stubs: none of the %d libraries in %s registers an aborting method", #libraries, folder))
end
