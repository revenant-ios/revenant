local md = import("modelio_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    md.compare("light", path.join(os.scriptdir(), "ModelIO", "light_main.m"), {
        {"temperature 6500 1.000 0.975 0.989 1.000", "temperature 6500 1.000 0.975 0.997 1.000"},
        {"temperature 2700 1.000 0.666 0.334 1.000", "temperature 2700 1.000 0.682 0.349 1.000"},
        {"temperature 1000 1.000 0.243 0.000 1.000", "temperature 1000 1.000 0.185 0.000 1.000"},
    })
end
