local tools = path.join(os.scriptdir(), "..", "tools")
local constant_values = import("constant_values", {rootdir = tools, anonymous = true})
local skeleton = import("skeleton", {rootdir = tools, anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})

local function bytes(...)
    local out = {}
    for _, code in ipairs({...}) do
        table.insert(out, string.char(code))
    end
    return table.concat(out)
end

function main()
    local text = "a\"b\\c?\n" .. bytes(0xc3, 0xa9)
    assert(constant_values.objc_literal(text) == "a\\\"b\\\\c\\?\\012\\303\\251",
           "the literal escapes the quote, the backslash and the question mark, and writes other bytes in octal, got " .. constant_values.objc_literal(text))

    local file = path.join(workspace.fresh("constant-values"), "constant-values.txt")
    io.writefile(file, "# sdk 26.2\n# macos 27.2 27B1\nkConst\t4c6174696e2d4b6174616b616e61\n")
    local recorded = constant_values.read_recorded(file)
    assert(recorded.values.kConst == "Latin-Katakana", "a row reads back as its bytes, got " .. tostring(recorded.values.kConst))
    assert(recorded.sdk == "26.2" and recorded.macos == "27.2 27B1", "the origin lines are read back, got " .. tostring(recorded.sdk) .. " " .. tostring(recorded.macos))

    local found = constant_values.read_macos({
        {framework = "Foundation", name = "NSStringTransformLatinToKatakana"},
        {framework = "CoreFoundation", name = "kCFStringTransformLatinKatakana"},
        {framework = "UIKit", name = "UIApplicationOpenSettingsURLString"},
    })
    assert(found.values.NSStringTransformLatinToKatakana ~= nil and found.values.NSStringTransformLatinToKatakana == found.values.kCFStringTransformLatinKatakana,
           "the Foundation constant is read as the CoreFoundation constant it wraps, got " .. tostring(found.values.NSStringTransformLatinToKatakana))
    assert(found.values.UIApplicationOpenSettingsURLString == nil and found.absent.UIApplicationOpenSettingsURLString,
           "a constant the macOS host does not export is reported absent and has no value")

    local staged = workspace.fresh("constant-values-skeleton")
    local frameworks = {{name = "Fake", import = "", unavailable = {}, rows = {
        {kind = "global variable", name = "kConst", symbol = "kConst", signature = "NSString *const", flags = ""},
        {kind = "global variable", name = "kNoValue", symbol = "kNoValue", signature = "NSString *const", flags = ""},
    }}}
    skeleton.write(staged, frameworks, {}, {}, {}, {}, {}, {}, {kConst = "Latin-Katakana"}, nil, nil,
                   {exports = {}, extensions = {}, accepted = {}})
    local source = io.readfile(path.join(staged, "Fake.m"))
    assert(source:find("revenant_value_kConst = (__bridge void *)@\"Latin-Katakana\";", 1, true),
           "the skeleton declares the recorded value of kConst as a constant string")
    assert(source:find("(void *)&revenant_value_kConst", 1, true),
           "the skeleton hands the value to the loader as the fallback of kConst")
    assert(source:find("_Static_assert(sizeof(revenant_global_kConst) == sizeof(void *)", 1, true),
           "the skeleton checks at compile time that a recorded value fits the constant")
    assert(not source:find("revenant_value_kNoValue", 1, true), "a constant without a recorded value gets no value")
    local unvalued = io.readfile(path.join(staged, "constants-without-value.txt"))
    assert(unvalued == "kNoValue\tFake\tNSString *const\n", "the constants without a value are listed by name, framework and type, got " .. unvalued)
end
