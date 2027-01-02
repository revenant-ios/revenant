local md = import("modelio_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    md.compare("camera", path.join(os.scriptdir(), "ModelIO", "camera_main.m"), {
        {"stereo shift left projection [1.308 0.000 0.000 0.000] [0.000 1.963 0.000 0.000] [0.031 0.000 -1.000 -1.000] [0.000 0.000 -0.200 0.000]",
         "stereo shift left projection [1.308 0.000 0.000 0.000] [0.000 1.963 0.000 0.000] [0.000 0.000 -1.000 -1.000] [0.000 0.000 -0.200 0.000]"},
    })
end
