local labelled = import("labelled", {rootdir = path.directory(os.scriptdir()), anonymous = true})

function main(firmware)
    labelled.run("nsdata", {"inside0", "inside1", "inside2", "inside3", "pastEnd", "farPastEnd", "beforeStart", "farBeforeStart", "regions", "empty"}, firmware)
end
