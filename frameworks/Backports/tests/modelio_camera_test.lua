local md = import("modelio_compare", {rootdir = os.scriptdir(), anonymous = true})

function main()
    md.compare("camera", path.join(os.scriptdir(), "ModelIO", "camera_main.m"), {
        {"stereo shift left projection [1.308 0.000 0.000 0.000] [0.000 1.963 0.000 0.000] [0.031 0.000 -1.000 -1.000] [0.000 0.000 -0.200 0.000]",
         "stereo shift left projection [1.308 0.000 0.000 0.000] [0.000 1.963 0.000 0.000] [0.000 0.000 -1.000 -1.000] [0.000 0.000 -0.200 0.000]"},
        {"bokeh blades 3 size 64 inside 1325 checksum 2779328 alpha 255 channels 64 bytes 16384",
         "bokeh blades 3 size 64 inside 1339 checksum 2763104 alpha 255 channels 64 bytes 16384"},
        {"bokeh blades 3 size 33 inside 330 checksum 182446 alpha 255 channels 33 bytes 4356",
         "bokeh blades 3 size 33 inside 338 checksum 181181 alpha 255 channels 33 bytes 4356"},
        {"bokeh blades 4 size 64 inside 2063 checksum 4290585 alpha 255 channels 64 bytes 16384",
         "bokeh blades 4 size 64 inside 2001 checksum 4137880 alpha 255 channels 64 bytes 16384"},
        {"bokeh blades 4 size 33 inside 521 checksum 283424 alpha 255 channels 33 bytes 4356",
         "bokeh blades 4 size 33 inside 489 checksum 262944 alpha 255 channels 33 bytes 4356"},
        {"bokeh blades 5 size 33 inside 600 checksum 326504 alpha 255 channels 33 bytes 4356",
         "bokeh blades 5 size 33 inside 601 checksum 327064 alpha 255 channels 33 bytes 4356"},
        {"bokeh blades 6 size 33 inside 654 checksum 355792 alpha 255 channels 33 bytes 4356",
         "bokeh blades 6 size 33 inside 653 checksum 355232 alpha 255 channels 33 bytes 4356"},
        {"bokeh blades 8 size 64 inside 2894 checksum 6017472 alpha 255 channels 64 bytes 16384",
         "bokeh blades 8 size 64 inside 2893 checksum 6017440 alpha 255 channels 64 bytes 16384"},
        {"bokeh blades 8 size 33 inside 722 checksum 392240 alpha 255 channels 33 bytes 4356",
         "bokeh blades 8 size 33 inside 721 checksum 392224 alpha 255 channels 33 bytes 4356"},
    })
end
