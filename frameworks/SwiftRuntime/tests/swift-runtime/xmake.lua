if is_plat("iphoneos") then
    return
end

local HERE = os.scriptdir()

local SCRIPTS = {
    date_format_style = "date_format_style_test.lua",
    localized_string = "localized_string_test.lua",
    locale_language = "locale_language_test.lua",
    url_percent_encoded = "url_percent_encoded_test.lua",
    file_handle_swift = "file_handle_swift_test.lua",
    presentation_intent = "presentation_intent_test.lua",
    attributed_string_markdown = "attributed_string_markdown_test.lua",
    symbol_effects = "symbol_effects_oracle_test.lua",
}

target("swift_runtime")
    set_kind("phony")
    set_default(false)
    add_tests("date_format_style", "locale_language", "url_percent_encoded", "file_handle_swift", "presentation_intent",
              "attributed_string_markdown", "symbol_effects", "localized_string")
    on_test(function (target, opt)
        local name = path.filename(opt.name)
        local ok = import("revenant.workspace", {anonymous = true}).task(target:name() .. "-" .. name, function ()
            return os.execv(os.programfile(), {"l", "-P", os.projectdir(), path.join(HERE, SCRIPTS[name])},
                            {try = true, curdir = os.projectdir()})
        end)
        if ok ~= 0 then
            opt.errors = name .. " failed"
        end
        return ok == 0
    end)
target_end()
