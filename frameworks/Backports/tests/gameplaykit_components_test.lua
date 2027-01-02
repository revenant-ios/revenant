local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("components", path.join(os.scriptdir(), "GameplayKit", "components_main.m"))
end
