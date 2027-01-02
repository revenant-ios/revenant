local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("agent", path.join(os.scriptdir(), "GameplayKit", "agent_main.m"))
end
