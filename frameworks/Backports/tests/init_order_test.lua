local macho = import("revenant.apple.macho", {anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})

local SETUP = "_revenant_backports_setup"
local DEFINE = "_revenant_backports_define"
local USAGE = "usage: xmake l -P . frameworks/Backports/tests/init_order_test.lua check FOLDER"

function describe(data, found)
    local description = {categories = false, unreadable = not found.symtab}
    local initialisers = {}
    local width, layout = 4, "<I4"
    if found.wide then
        width, layout = 8, "<I8"
    end
    for _, section in ipairs(found.sections) do
        if section.name == "__port_catlist" and section.size > 0 then
            description.categories = true
        elseif section.name == "__mod_init_func" then
            for offset = 0, section.size - width, width do
                table.insert(initialisers, string.unpack(layout, data, found.base + section.offset + offset + 1) & ~1)
            end
        end
    end
    local function position(symbol)
        local address = macho.symbol(data, found, symbol)
        if address then
            for index, initialiser in ipairs(initialisers) do
                if initialiser == address & ~1 then
                    return index
                end
            end
        end
    end
    description.setup = position(SETUP)
    description.defines = macho.symbol(data, found, DEFINE) ~= nil
    return description
end

function problems(name, description)
    local found = {}
    if description.unreadable then
        return {name .. ": it has no symbol table, so its initialisers cannot be read"}
    end
    if description.categories and not description.setup then
        table.insert(found, name .. ": it has categories of its own and revenant_backports_setup is not among its initialisers, so they are never added")
    end
    if description.defines and not description.setup then
        table.insert(found, name .. ": it has copies of the system's constants and revenant_backports_setup is not among its initialisers, so they stay empty")
    end
    return found
end

local function check(folder)
    local libraries = os.files(path.join(folder, "*.dylib"))
    table.sort(libraries)
    local checked, failures = 0, {}
    for _, library in ipairs(libraries) do
        local data = macho.read(library)
        for _, found in ipairs(macho.images(data)) do
            local description = describe(data, found)
            table.join2(failures, problems(path.filename(library), description))
            if description.setup then
                checked = checked + 1
            end
        end
    end
    for _, failure in ipairs(failures) do
        print(failure)
    end
    if #failures > 0 then
        raise("init order: %d problem(s) in %s", #failures, folder)
    end
    if checked == 0 then
        raise("init order: no library in %s has revenant_backports_setup; a check that reads nothing would pass for every library", folder)
    end
    print(string.format("init order: revenant_backports_setup is among the initialisers of %d of %d libraries; none is missing where it is needed", checked, #libraries))
end

function main(command, folder)
    if command ~= "check" or not folder then
        raise(USAGE)
    end
    check(folder)
end
