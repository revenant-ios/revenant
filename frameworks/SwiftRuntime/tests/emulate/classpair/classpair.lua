local labelled = import("labelled", {rootdir = path.directory(os.scriptdir()), anonymous = true})

function main(firmware)
    labelled.run("classpair", {"makeCast", "makeNoCast", "makeBitCast", "makeRegisteredCast", "makeLikeExpo"}, firmware)
end
