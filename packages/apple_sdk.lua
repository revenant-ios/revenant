local named = get_config("apple_sdk") or ""
local sdk = named ~= "" and named or apple_sdk_release()
for _, name in ipairs({"activitykit", "appintents", "authenticationservices", "backports", "cloudkit", "createml", "cryptokit", "iosurface", "musickit", "network", "realityfoundation", "realitykit", "spatial", "storekit", "swift-data", "swiftui", "tipkit", "translation", "uniformtypeidentifiers", "weatherkit", "widgetkit"}) do
    add_requireconfs(name, {configs = {apple_sdk = sdk}})
    add_requireconfs("**." .. name, {configs = {apple_sdk = sdk}})
end
