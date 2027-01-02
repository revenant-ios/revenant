local gk = import("gameplaykit_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    gk.compare("tree_numeric", path.join(os.scriptdir(), "GameplayKit", "tree_numeric_main.m"), {
        {"L1 5 20 80: [-5..12.5]roll [12.75..19.75]fly [20..20]jump [20.25..100]fly", "L1 5 20 80: [-5..4.75]jump [5..5]roll [5.25..50]jump [50.25..100]fly"},
        {"L2 20 5 80: [-5..12.5]roll [12.75..19.75]fly [20..20]jump [20.25..100]fly", "L2 20 5 80: [-5..19.75]roll [20..20]jump [20.25..79.75]roll [80..80]fly [80.25..100]roll"},
        {"L3 5 20 50 80: [-5..12.5]roll [12.75..35]jump [35.25..79.75]walk [80..80]fly [80.25..100]walk", "L3 5 20 50 80: [-5..19.75]roll [20..20]jump [20.25..35]roll [35.25..79.75]walk [80..80]fly [80.25..100]walk"},
        {"L4 5 10 15 20: [-5..7.5]a [7.75..17.5]b [17.75..100]c", "L4 5 10 15 20: [-5..7.5]a [7.75..19.75]b [20..20]c [20.25..100]b"},
        {"L5 10 20 30 40 ABAB: [-5..15]A [15.25..29.75]B [30..30]A [30.25..100]B", "L5 10 20 30 40 ABAB: [-5..19.75]A [20..20]B [20.25..39.75]A [40..40]B [40.25..100]A"},
        {"L6 10 20 30 40 ABBA: [-5..15]A [15.25..35]B [35.25..100]A", "L6 10 20 30 40 ABBA: [-5..9.75]B [10..10]A [10.25..35]B [35.25..100]A"},
        {"L7 10 30 AB: [-5..9.75]B [10..10]A [10.25..100]B", "L7 10 30 AB: [-5..29.75]A [30..30]B [30.25..100]A"},
        {"L1 answer 37 -> fly", "L1 answer 37 -> jump"},
        {"plain action at 15 is first 1, at 25 is second 1", "plain action at 15 is first 1, at 25 is second 0"},
        {"round trip class GKDecisionTree answers 37 fly 5 roll", "round trip class GKDecisionTree answers 37 jump 5 roll"},
        {"colour pink -> c", "colour pink -> a"},
        {"colour empty -> c", "colour empty -> a"},
        {"colour nil -> c", "colour nil -> a"},
        {"colour null -> c", "colour null -> a"},
    })
end
