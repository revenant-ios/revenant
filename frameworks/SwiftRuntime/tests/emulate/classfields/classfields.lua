local labelled = import("labelled", {rootdir = path.directory(os.scriptdir()), anonymous = true})

function main(firmware)
    labelled.run("classfields", {"systemType", "runtimeType", "objectiveC", "subclass", "observable"}, firmware)
end
