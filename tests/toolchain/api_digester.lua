local DEFAULT_TARGET = "arm64-apple-ios26.2"

local function run(program, args)
    local output, failure
    try { function ()
        output = os.iorunv(program, args)
    end, catch { function (errors)
        failure = tostring(errors)
    end } }
    if failure then
        return false, failure
    end
    return true, output
end

local function xcrun(tool, args)
    return run("xcrun", table.join({tool}, args))
end

local function repeated(flag, values)
    local out = {}
    for _, value in ipairs(values or {}) do
        table.insert(out, flag)
        table.insert(out, value)
    end
    return out
end

function baseline_sdk(opt)
    if opt and opt.sdk then
        return opt.sdk
    end
    local project = import("core.project.project")
    local sdks = import("revenant.apple.sdk", {anonymous = true})
    local package = assert(project.required_package("iphoneos-sdk"), "the project requires no package iphoneos-sdk")
    return sdks.folder(package:installdir(), sdks.apple_sdk_release())
end

function differences(found, scratch, module, sources, opt)
    opt = opt or {}
    local target = opt.target or DEFAULT_TARGET
    local sdk = opt.sdk
    assert(sdk, "the digester check needs the iOS SDK of " .. target .. " as opt.sdk")
    local work = path.join(scratch, "api-" .. module)
    local ours = path.join(work, "ours")
    os.rm(work)
    os.mkdir(ours)
    local files = opt.files or os.files(path.join(sources, "*.swift"))
    local built, errors = run("xcrun", table.join({"--sdk", "iphoneos", "swiftc", "-parse-as-library", "-emit-module",
        "-emit-module-path", path.join(ours, module .. ".swiftmodule"), "-module-name", module, "-target", target, "-sdk", sdk},
        opt.compile or {}, repeated("-I", opt.search), files))
    if not built then
        table.insert(found, "the iOS module " .. module .. " does not compile for the API check: " .. errors)
        return
    end
    local apple = path.join(work, "apple.json")
    local dumped, dump_errors = xcrun("swift-api-digester", {"-dump-sdk", "-module", module, "-sdk", sdk, "-target", target, "-o", apple})
    local diag = path.join(work, "diag.txt")
    local diagnosed, diag_errors = xcrun("swift-api-digester", table.join({"-diagnose-sdk", "-baseline-path", apple, "-I", ours},
        repeated("-I", opt.search), {"-sdk", sdk, "-target", target, "-module", module, "-o", diag, "-disable-fail-on-error"}))
    if not dumped or not diagnosed then
        table.insert(found, "swift-api-digester does not run for " .. module .. ": " .. tostring(dump_errors) .. tostring(diag_errors))
        return
    end
    local reported = {}
    for line in io.readfile(diag):gmatch("[^\n]+") do
        local text = line:match("^%s*(.-)%s*$")
        if text ~= "" and text:sub(1, 2) ~= "/*" then
            reported[text] = true
        end
    end
    return reported
end

function check(found, scratch, module, sources, gaps, opt)
    local reported = differences(found, scratch, module, sources, opt)
    if not reported then
        return
    end
    local known, groups = {}, {}
    for line in io.readfile(gaps):gmatch("[^\n]+") do
        local key = line:match("^(.-)\t")
        key = key or line
        if key:sub(-1) == "*" then
            table.insert(groups, key:sub(1, -2))
        else
            known[key] = true
        end
    end
    local function grouped(text)
        for _, prefix in ipairs(groups) do
            if text:sub(1, #prefix) == prefix then
                return true
            end
        end
        return false
    end
    for text in pairs(reported) do
        if not known[text] and not grouped(text) then
            table.insert(found, "the interface of " .. module .. " differs from Apple's and the difference has no reason in "
                .. path.filename(gaps) .. ": " .. text)
        end
    end
    for text in pairs(known) do
        if not reported[text] then
            table.insert(found, path.filename(gaps) .. " names a difference the check of " .. module .. " no longer reports: " .. text)
        end
    end
end
