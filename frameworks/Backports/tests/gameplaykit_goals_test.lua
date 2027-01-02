local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("goals", path.join(os.scriptdir(), "GameplayKit", "goals_main.m"), {
        {"flee moves away from the target 0", "flee moves away from the target 1"},
        {"reach target speed from rest keeps still 0", "reach target speed from rest keeps still 1"},
        {"separate moves away from the neighbour 0", "separate moves away from the neighbour 1"},
        {"seek moves toward the target 0", "seek moves toward the target 1"},
        {"intercept moves toward the predicted target 0", "intercept moves toward the predicted target 1"},
        {"stay on path moves back toward the path 0", "stay on path moves back toward the path 1"},
    })
end
