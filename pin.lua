local pinned = "e00bbb2f835b75a153deb6d44fea84dfc103ee2f"

add_repositories("toolchain-index https://github.com/revenant-ios/toolchain.git main")
add_addons("toolchain " .. pinned)
function revenant_toolchain_recipes()
    return "installed"
end
includes("@addon/toolchain/toolchain")

local ready = revenant_toolchain_root ~= nil
local root = ready and revenant_toolchain_root() or nil

add_repositories("revenant " .. os.scriptdir())

function toolchain_ready()
    return ready
end

function toolchain_path(...)
    return path.join(root, ...)
end

function toolchain_include(name)
    includes(path.join(root, "includes", name))
end

if ready then
    includes(toolchain_path("tests", "suites.lua"))
    if is_plat("iphoneos") then
        toolchain_include("apple-ios")
    end
    if has_config("emulate") then
        toolchain_include("emulate")
    end
end
