local layout = import("revenant.apple.device_layout", {anonymous = true})
local runs = import("revenant.emulate_runs", {anonymous = true})

local PROGRAM = "emulateinstall"
local PROJECT = "org.revenant.emulateinstall"
local INSTALLED = path.join(layout.libexec(), PROGRAM)

function main(firmware)
    local out, xmake = runs.prepare("install", path.join(os.scriptdir(), "..", "..", "..", "..", ".."),
                                    os.files(path.join(os.scriptdir(), "*")), firmware)
    if #runs.images_of(PROJECT) ~= 0 then
        raise("cleaning the images of this project left %s", runs.images_of(PROJECT)[1])
    end
    local install = path.join(out, "install.log")
    xmake({"emulate", "install"}, install)
    local output = runs.lines(install)
    for index = math.max(1, #output - 2), #output do
        print("  " .. output[index])
    end

    local built
    for _, file in ipairs(os.files(path.join(out, "build", "**", PROGRAM))) do
        if os.isfile(file) then
            built = file
            break
        end
    end
    if not built then
        raise("the project was not built, so there is nothing to look for in the image; see %s", path.join(out, "build.log"))
    end

    local image = runs.images_of(PROJECT)[1]
    if not image then
        raise("the install wrote no image.json, so it placed nothing it named; see %s", install)
    end
    local rootfs = path.join(image, "rootfs")
    print("the image is " .. rootfs)

    local target = path.join(rootfs, INSTALLED)
    local problems = {}
    if not os.exists(target) then
        table.insert(problems, "the directory the program belongs in is not there: " .. target)
        local usr = path.join(rootfs, "usr", "*")
        local listed = {}
        for _, entry in ipairs(os.files(usr)) do
            table.insert(listed, entry)
        end
        for _, entry in ipairs(os.dirs(usr)) do
            table.insert(listed, entry)
        end
        table.sort(listed)
        for _, entry in ipairs(listed) do
            table.insert(problems, "  " .. entry)
        end
        table.insert(problems, "the install reported success and placed nothing")
    elseif not os.isfile(target) then
        table.insert(problems, target .. " is not a file")
    else
        print("the program is at " .. target .. ", " .. os.filesize(target) .. " B")
        local built_uuid = runs.uuid(built)
        local installed_uuid = runs.uuid(target)
        print("  built     " .. (built_uuid or "no LC_UUID"))
        print("  installed " .. (installed_uuid or "no LC_UUID"))
        if not built_uuid or not installed_uuid then
            table.insert(problems, "  one of the two has no LC_UUID, so they cannot be told apart")
        elseif built_uuid == installed_uuid then
            print("  MATCH: the image holds this build's program")
        else
            table.insert(problems, "  MISMATCH: the image holds another build's program")
        end
    end
    if #problems > 0 then
        raise("%s", table.concat(problems, "\n"))
    end
end
