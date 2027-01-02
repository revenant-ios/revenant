local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("minmax", path.join(os.scriptdir(), "GameplayKit", "minmax_values_main.m"))
end
