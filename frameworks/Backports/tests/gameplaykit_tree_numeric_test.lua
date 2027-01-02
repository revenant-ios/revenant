local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("tree_numeric", path.join(os.scriptdir(), "GameplayKit", "tree_numeric_main.m"))
end
