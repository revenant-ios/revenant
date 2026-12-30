local function links(folder)
    local found = {}
    for _, link in ipairs(os.iorunv("find", {folder, "-type", "l"}):trim():split("\n", {plain = true})) do
        table.insert(found, path.relative(link, folder) .. " -> " .. os.readlink(link))
    end
    table.sort(found)
    return table.concat(found, ", ")
end

function failures(opt)
    local fixtures = import("fixtures", {rootdir = opt.addon, anonymous = true})
    local stage = import("stage", {rootdir = path.join(os.projectdir(), "frameworks", "WebKit", "src", "modules"), anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    local build = path.join(folder, "build")
    local framework = path.join(build, "Engine.framework")
    io.writefile(path.join(build, "headers", "Engine.h"), "engine\n")
    io.writefile(path.join(build, "headers", "nested", "Part.h"), "part\n")
    io.writefile(path.join(build, "single.h"), "single\n")
    io.writefile(path.join(framework, "Versions", "A", "Engine"), "binary\n")
    io.writefile(path.join(framework, ".hidden"), "hidden\n")
    os.ln("A", path.join(framework, "Versions", "Current"))
    os.ln("Versions/Current/Engine", path.join(framework, "Engine"))
    os.ln(path.join(build, "headers"), path.join(framework, "PrivateHeaders"))
    os.ln(path.join(build, "headers", "nested"), path.join(build, "headers", "again"))
    os.ln("../../../single.h", path.join(framework, "Versions", "A", "single.h"))

    local installed = path.join(folder, "install")
    stage.copy_tree(framework, installed)
    stage.copy_tree(framework, installed)
    os.rm(build)
    local copy = path.join(installed, "Engine.framework")
    local expected = "Engine -> Versions/Current/Engine, Versions/Current -> A"
    if links(copy) ~= expected then
        table.insert(found, "a copied framework keeps the links that stay in it and no other: " .. links(copy))
    end
    for file, content in pairs({["Engine"] = "binary\n", [".hidden"] = "hidden\n", ["PrivateHeaders/Engine.h"] = "engine\n", ["PrivateHeaders/nested/Part.h"] = "part\n",
                                ["PrivateHeaders/again/Part.h"] = "part\n", ["Versions/A/single.h"] = "single\n"}) do
        local copied = path.join(copy, file)
        if not os.isfile(copied) or io.readfile(copied) ~= content then
            table.insert(found, file .. " of a copied framework is read once the build directory is gone")
        end
    end
    if os.isdir(path.join(copy, "Engine.framework")) or os.isdir(path.join(copy, "PrivateHeaders", "headers")) then
        table.insert(found, "a second copy goes over the first, not into it")
    end
    os.tryrm(folder)
    return found
end
