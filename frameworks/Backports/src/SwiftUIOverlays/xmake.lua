if not is_plat("iphoneos") then
    return
end

includes("../Swift/overlays.lua")
add_requires("revenant@swiftui", {alias = "swiftui"})

local SRC = path.directory(os.scriptdir())

swift_target("Translation", "static")
    add_packages("swiftui")
    on_load(function (target)
        target:add("files", path.join(SRC, "Translation", "*.swift"))
    end)

swift_target("ContactsUI", "static")
    add_packages("swiftui")
    add_values("swift.flags", "-Xfrontend", "-import-underlying-module")
    on_load(function (target)
        target:add("files", path.join(SRC, "ContactsUI", "*.swift"))
    end)

swift_overlay("swiftTranslation", "Translation", {concurrency = true, packages = {"swiftui"}})
