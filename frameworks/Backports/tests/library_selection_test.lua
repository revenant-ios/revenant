local workspace = import("revenant.workspace", {anonymous = true})
local tools = path.absolute(path.join(os.scriptdir(), "..", "tools"))

local PROJECT = [[
includes("TOOLS/library_list.lua", "TOOLS/subset.lua")
local libraries, problem = backports_subset(backports_libraries(), os.getenv("REVENANT_BACKPORTS_LIBRARIES"))
if problem then
    backports_refuse(problem)
end
for _, library in ipairs(libraries) do
    print("library " .. library.name)
end
]]

local function configure(folder, selected)
    local log = path.join(folder, "configure.log")
    local status = os.execv(os.programfile(), {"f", "-P", folder, "-c", "-y"},
                            {curdir = folder, envs = {REVENANT_BACKPORTS_LIBRARIES = selected}, stdout = log, stderr = log, try = true})
    return status, io.readfile(log)
end

function main()
    local folder = workspace.run("backports-tests", "library-selection")
    io.writefile(path.join(folder, "xmake.lua"), (PROJECT:gsub("TOOLS", function () return tools end)))
    local status, said = configure(folder, "FoundationBackports")
    assert(status == 0 and said:find("library FoundationBackports", 1, true), "a library of the list is selected, and the configure said: " .. said)
    status, said = configure(folder, "FoundationBackports,NoSuchBackports")
    assert(status ~= 0, "a name that is no library must fail the configure")
    assert(said:find("the selection of Backports libraries names NoSuchBackports, which is no Backports library", 1, true),
           "the failure must name the library, and it said: " .. said)
end
