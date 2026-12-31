local layout = import("revenant.apple.device_layout", {anonymous = true})

local LABEL = "org.revenant.gateway"
local APPLICATIONS = "/private/var/mobile/Applications"
local SYSTEM_VERSION = "/System/Library/CoreServices/SystemVersion.plist"

local function libraries(target)
    local found = {}
    for _, dependency in ipairs(target:orderdeps()) do
        local installed = dependency:values("gateway.install")
        if installed then
            table.insert(found, {target = dependency, installed = installed, replaces = dependency:values("gateway.replaces")})
        end
    end
    table.sort(found, function (a, b) return a.installed < b.installed end)
    return found
end

function changes(target, undo)
    local arguments = {}
    for _, library in ipairs(libraries(target)) do
        if library.replaces then
            table.insert(arguments, undo and library.installed .. "=" .. library.replaces or library.replaces .. "=" .. library.installed)
        end
    end
    assert(#arguments > 0, "target(%s) has no umbrella library among its dependencies", target:name())
    return arguments
end

function program(target)
    return layout.libexec() .. "/" .. target:filename()
end

function job()
    return layout.system_folder("launch_daemons") .. "/" .. LABEL .. ".plist"
end

local function job_text(target)
    local lines = {
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">',
        '<plist version="1.0">',
        "<dict>",
        "\t<key>Label</key>",
        "\t<string>" .. LABEL .. "</string>",
        "\t<key>ProgramArguments</key>",
        "\t<array>"
    }
    for _, argument in ipairs(table.join(program(target), "--watch", SYSTEM_VERSION, changes(target), APPLICATIONS)) do
        table.insert(lines, "\t\t<string>" .. argument .. "</string>")
    end
    return table.concat(table.join(lines, "\t</array>", "\t<key>KeepAlive</key>", "\t<true/>", "</dict>", "</plist>"), "\n") .. "\n"
end

local function on_device(body)
    return table.join("if [ -z \"${DPKG_ROOT:-}\" ]; then", body, "fi")
end

local function script(body)
    return table.concat(table.join("#!/bin/sh", "set -e", body), "\n") .. "\n"
end

function maintainer_scripts(target)
    return path.absolute(path.join(target:autogendir(), "scripts"))
end

function install(target)
    local root = target:installdir()
    for _, library in ipairs(libraries(target)) do
        local destination = layout.within(root, library.installed)
        os.mkdir(path.directory(destination))
        os.vcp(library.target:targetfile(), destination)
    end
    local plist = layout.within(root, job())
    io.writefile(plist, job_text(target))
    local folder = maintainer_scripts(target)
    local undo = table.concat(table.join(program(target), SYSTEM_VERSION, changes(target, true), APPLICATIONS), " ")
    io.writefile(path.join(folder, "postinst"), script(on_device({"    launchctl load " .. job()})))
    io.writefile(path.join(folder, "prerm"), script(on_device({
        "    launchctl unload " .. job(),
        "    if [ \"$1\" = remove ] && ! " .. undo .. "; then",
        "        echo \"the files named above were left as they are\" >&2",
        "    fi"
    })))
end
