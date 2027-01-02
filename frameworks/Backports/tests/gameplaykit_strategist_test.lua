local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("strategist", path.join(os.scriptdir(), "GameplayKit", "strategist_main.m"))
end
