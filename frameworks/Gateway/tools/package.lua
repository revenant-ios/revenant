local layout = import("revenant.apple.device_layout", {anonymous = true})
local macho = import("revenant.apple.macho", {anonymous = true})
local platform = import("revenant.apple.platform", {anonymous = true})

local LABEL = "org.revenant.gateway"
local APPLICATIONS = "/private/var/mobile/Applications"
local SWIFT = "/usr/lib/swift"
local RUNTIME = layout.lib(LABEL) .. "/swift"
local UMBRELLAS = layout.lib(LABEL) .. "/umbrellas"
local TRIGGERED = "interest " .. layout.system_applications() .. "\n"
local RELEASE_TELLER = "/usr/lib/libSystem.B.dylib"
local SYSTEM_VERSION = "/System/Library/CoreServices/SystemVersion.plist"

local function libraries(target)
    local found = {}
    for _, dependency in ipairs(target:orderdeps()) do
        local installed = dependency:values("gateway.install")
        if installed then
            local linked = dependency:values("gateway.stands_for") ~= nil
            table.insert(found, {target = dependency, installed = installed, linked = linked,
                                 kept = linked and UMBRELLAS .. "/" .. dependency:filename() or installed,
                                 replaces = dependency:values("gateway.in_ios_6") and dependency:values("gateway.stands_for")})
        end
    end
    table.sort(found, function (a, b) return a.installed < b.installed end)
    return found
end

function shared_libraries(target, alias)
    local found = {}
    for _, package in ipairs((platform.shared_packages(target, {alias}))) do
        for _, installed in ipairs(table.orderkeys(package.held)) do
            table.insert(found, {source = layout.within(package.root, installed), installed = installed})
        end
    end
    assert(#found > 0, "target(%s) holds no shared library of %s", target:name(), alias)
    return found
end

function shared_library(target, alias, name)
    for _, library in ipairs(shared_libraries(target, alias)) do
        if path.filename(library.installed) == name then
            return library
        end
    end
    raise("target(%s) finds no %s among the libraries of %s", target:name(), name, alias)
end

local function rename(target, file, names, identity)
    local arguments = identity and {"-id", identity} or {}
    for _, library in ipairs(macho.images(macho.read(file))[1].libraries) do
        if names[library] then
            table.join2(arguments, {"-change", library, names[library]})
        end
    end
    if #arguments > 0 then
        os.vrunv("xcrun", table.join("install_name_tool", arguments, file))
        platform.sign(target, file)
    end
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
    for _, argument in ipairs(table.join(program(target), "--watch", "--except", layout.lib_root() .. "/", SYSTEM_VERSION, changes(target), APPLICATIONS)) do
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
        os.mkdir(path.directory(layout.within(root, library.kept)))
        os.vcp(library.target:targetfile(), layout.within(root, library.kept))
        if library.linked then
            os.mkdir(path.directory(layout.within(root, library.installed)))
            os.ln(library.kept, layout.within(root, library.installed))
        end
    end
    local runtime, own, all = shared_libraries(target, "swift-runtime"), {}, {}
    for _, library in ipairs(runtime) do
        own[library.installed] = SWIFT .. "/" .. path.filename(library.installed)
    end
    for _, library in ipairs(libraries(target)) do
        rename(target, layout.within(root, library.kept), own)
        if library.replaces and library.replaces ~= RELEASE_TELLER then
            all[library.replaces] = library.installed
        end
    end
    table.join2(all, own)
    os.mkdir(layout.within(root, SWIFT))
    os.mkdir(layout.within(root, RUNTIME))
    for _, library in ipairs(runtime) do
        local name = path.filename(library.installed)
        local file = layout.within(root, RUNTIME .. "/" .. name)
        os.vcp(library.source, file)
        rename(target, file, all, own[library.installed])
        os.ln(RUNTIME .. "/" .. name, layout.within(root, own[library.installed]))
    end
    local plist = layout.within(root, job())
    io.writefile(plist, job_text(target))
    local folder = maintainer_scripts(target)
    local undo = table.concat(table.join(program(target), SYSTEM_VERSION, changes(target, true), APPLICATIONS, layout.system_applications()), " ")
    local change = table.concat(table.join(program(target), "--except", layout.lib_root() .. "/", SYSTEM_VERSION, changes(target), layout.system_applications()), " ")
    io.writefile(path.join(folder, "triggers"), TRIGGERED)
    io.writefile(path.join(folder, "postinst"), script(on_device({
        "    if [ \"$1\" = configure ]; then",
        "        launchctl load " .. job(),
        "    fi",
        "    if ! " .. change .. "; then",
        "        echo \"the files named above were left as they are\" >&2",
        "    fi"
    })))
    io.writefile(path.join(folder, "prerm"), script(on_device({
        "    launchctl unload " .. job(),
        "    if [ \"$1\" = remove ] && ! " .. undo .. "; then",
        "        echo \"the files named above were left as they are\" >&2",
        "    fi"
    })))
end
