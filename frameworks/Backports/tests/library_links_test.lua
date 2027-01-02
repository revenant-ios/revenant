local LIBRARY_LIST = import("library_list", {rootdir = path.join(os.scriptdir(), "..", "tools"), anonymous = true})
local LOWERING = import("@addon.toolchain.revenant.apple.lowered", {anonymous = true}).lowering_folder()
local SRC = path.absolute(path.join(os.scriptdir(), "..", "src"))

local LIBRARIES = LIBRARY_LIST.backports_libraries()
local library_of_folder, library_named = {}, {}
for _, library in ipairs(LIBRARIES) do
    library_of_folder[library.folder] = library.name
    library_named[library.name] = library
end

local function depends_on(from, to)
    local seen, queue = {}, {from}
    while #queue > 0 do
        local name = table.remove(queue)
        for _, dependency in ipairs(library_named[name].libraries or {}) do
            if dependency == to then
                return true
            end
            if not seen[dependency] and library_named[dependency] then
                seen[dependency] = true
                table.insert(queue, dependency)
            end
        end
    end
    return false
end

local device = {}
for line in io.lines(path.join(LOWERING, "device-globals.txt")) do
    if string.sub(line, 1, 1) ~= "#" and line ~= "" then
        local name = string.match(line, "^([^\t]+)\t")
        assert(name, "a malformed row in device-globals.txt: " .. line)
        device[name] = true
    end
end

local files = {}
for _, pattern in ipairs({"**.m", "**.mm", "**.c", "**.h"}) do
    for _, file in ipairs(os.files(path.join(SRC, pattern))) do
        table.insert(files, file)
    end
end
table.sort(files)

local defined_in, used_in = {}, {}
for _, file in ipairs(files) do
    local folder = string.match(file, "/src/([^/]+)/")
    for line in (io.readfile(file) .. "\n"):gmatch("(.-)\n") do
        local code = string.gsub(line, '"[^"]*"', '""')
        local name = string.match(code, "^%S.-BACKPORT_IMPL%(([%w_]+)%)%s*=")
        if name then
            defined_in[name] = defined_in[name] or {}
            defined_in[name][folder] = true
        end
    end
end

for _, file in ipairs(files) do
    local folder = string.match(file, "/src/([^/]+)/")
    for line in (io.readfile(file) .. "\n"):gmatch("(.-)\n") do
        local code = string.gsub(string.gsub(line, '"[^"]*"', '""'), "BACKPORT_IMPL%([%w_]+%)", "")
        for identifier in string.gmatch(code, "[%a_][%w_]*") do
            if defined_in[identifier] then
                used_in[identifier] = used_in[identifier] or {}
                used_in[identifier][folder] = true
            end
        end
    end
end

local violations = {}
for name, definers in pairs(defined_in) do
    if not device[name] then
        for user in pairs(used_in[name] or {}) do
            local user_library = library_of_folder[user]
            for definer in pairs(definers) do
                local definer_library = library_of_folder[definer]
                if user_library and definer_library and user ~= definer and not depends_on(user_library, definer_library) then
                    table.insert(violations, string.format("%s reads %s, which the device does not export and %s defines, without linking %s", user_library, name, definer_library, definer_library))
                end
            end
        end
    end
end
table.sort(violations)
local names = 0
for name in pairs(defined_in) do
    if not device[name] and used_in[name] then
        names = names + 1
    end
end
print(string.format("library_links: %d names the device does not export are read by a library and defined by one of ours; %d readers do not link the definer", names, #violations))
for _, violation in ipairs(violations) do
    print("  " .. violation)
end
assert(#violations == 0, "a library reads a global that the device does not export and only another library of ours defines, without linking that library, so on the device the read is NULL")
