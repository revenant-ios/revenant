local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("noise", path.join(os.scriptdir(), "GameplayKit", "noise_main.m"), {
        {"component picks by selection: 0.2500", "component picks by selection: -0.5000"},
        {"component picks low selection: -0.3750", "component picks low selection: 0.2500"},
    })
end
