local tools = path.join(os.scriptdir(), "..", "tools")
local missing = import("missing", {rootdir = tools, anonymous = true})

local function count(list, predicate)
    local n = 0
    for _, item in ipairs(list) do
        if predicate(item) then
            n = n + 1
        end
    end
    return n
end

function main()
    local entries = {
        {kind = "class", name = "INA", framework = "Intents", intro = 9000},
        {kind = "class", name = "INB", framework = "Intents", intro = 12000},
        {kind = "class", name = "NSX", framework = "Foundation", intro = nil},
        {kind = "class", name = "NSY", framework = "Foundation", intro = 2000},
        {kind = "C function", name = "fn", framework = "Foundation", intro = 3000},
        {kind = "global variable", name = "kOne", framework = "UIKit", intro = 7000},
        {kind = "global variable", name = "kTwo", framework = "UIKit", intro = 7000},
    }
    local provided = {["class|INB"] = true, ["symbol|kTwo"] = true}
    local device = {["class|NSY"] = true}

    local report = missing.analyse(entries, provided, device)

    local intents = report.frameworks.Intents["class"]
    assert(intents.total == 2 and intents.missing == 1 and intents.missing_to10 == 1,
           "Intents classes: wanted total 2, missing 1, missing to iOS 10 1, got " .. intents.total .. ", " .. intents.missing .. ", " .. intents.missing_to10)
    local foundation = report.frameworks.Foundation
    assert(foundation["class"].total == 2 and foundation["class"].missing == 1 and foundation["class"].missing_to10 == 1,
           "Foundation classes: NSY is in the device image, so only NSX is missing with no release")
    assert(foundation["C function"].missing == 1 and foundation["C function"].missing_to10 == 1,
           "Foundation function fn was introduced in iOS 3, so it is missing and counted up to iOS 10")
    local uikit = report.frameworks.UIKit["global variable"]
    assert(uikit.total == 2 and uikit.missing == 1 and uikit.missing_to10 == 1, "UIKit constants: only kOne is missing")

    assert(report.intros["class"]["iOS 9"] == 1 and report.intros["class"]["iOS 12"] == nil,
           "a class introduced in iOS 9 is missing and grouped under iOS 9, and INB is provided")
    assert(report.intros["class"]["none"] == 1, "a class with no release in its declaration is grouped under none")
    assert(report.intros["global variable"]["iOS 7"] == 1, "the missing constant introduced in iOS 7 is grouped under iOS 7")
    assert(count(report.missing, function (item) return item.name == "kTwo" end) == 0, "kTwo is provided and must not be listed")
    assert(#report.missing == 4, "four missing entries, got " .. #report.missing)

    local text = missing.report_text(report)
    assert(text:find("Intents", 1, true) and text:find("iOS 9", 1, true), "the text names the framework and the iOS version")
    assert(text:find("INA", 1, true) and not text:find("INB", 1, true), "the detail lists missing names only")
end
