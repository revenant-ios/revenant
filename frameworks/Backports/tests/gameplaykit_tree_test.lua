local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("tree", path.join(os.scriptdir(), "GameplayKit", "tree_main.m"))
end
