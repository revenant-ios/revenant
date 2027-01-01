local ast = import("ast", {rootdir = os.scriptdir(), anonymous = true})

local PROTOCOLS = {NSCopying = true, NSSecureCoding = true, NSObject = true}

local function lines_of(text)
    return {lines = function ()
        return string.gmatch(text, "[^\n]+")
    end}
end

local function labels_of(selector)
    local labels = {}
    for label in string.gmatch(selector, "([^:]+):") do
        table.insert(labels, label)
    end
    return labels
end

local OWNERSHIP = {"__strong", "__weak", "__unsafe_unretained", "__autoreleasing"}

local function signature_type(text)
    local out = text
    for _, word in ipairs(OWNERSHIP) do
        out = string.gsub(out, "%s*" .. word .. "%f[^%w_]", "")
    end
    return out
end

local function parameters_of(node)
    local out = {}
    for _, param in ipairs(ast.children_of(node, "ParmVarDecl")) do
        table.insert(out, {name = param.name, type = signature_type(param.type)})
    end
    return out
end

local function protocols_of(node)
    local out = {}
    for _, child in ipairs(ast.children_of(node, "ObjCProtocol")) do
        table.insert(out, child.type)
    end
    return out
end

local function properties_of(node)
    local out = {}
    for _, child in ipairs(node.children) do
        if child.kind == "ObjCPropertyDecl" and not child.implicit and child.name ~= nil then
            table.insert(out, {name = child.name, type = child.type, readonly = child.flags.readonly == true,
                copy = child.flags.copy == true, unavailable = ast.has_unavailable(child)})
        end
    end
    return out
end

local function methods_of(node)
    local out = {}
    for _, child in ipairs(node.children) do
        if child.kind == "ObjCMethodDecl" and not child.implicit and child.name ~= nil then
            table.insert(out, {selector = child.name, class_method = child.class_method == true,
                params = parameters_of(child), unavailable = ast.has_unavailable(child)})
        end
    end
    return out
end

local function unique(list, key)
    local out, seen = {}, {}
    for _, item in ipairs(list) do
        local id = key(item)
        if not seen[id] then
            seen[id] = true
            table.insert(out, item)
        end
    end
    return out
end

function classes_of(text, prefix)
    local classes = {}
    local function inside(file)
        return file ~= nil and string.sub(file, 1, #prefix) == prefix
    end
    ast.scan(lines_of(text), function (top)
        if top.kind == "ObjCInterfaceDecl" and top.name and #top.children > 0 then
            local super = ast.children_of(top, "super")[1]
            local found = {super = super and super.type, protocols = protocols_of(top), properties = properties_of(top),
                methods = methods_of(top), unavailable = ast.has_unavailable(top)}
            local known = classes[top.name]
            if known == nil then
                classes[top.name] = {name = top.name, super = found.super or "NSObject", protocols = found.protocols,
                    properties = found.properties, methods = found.methods, unavailable = found.unavailable}
            else
                known.super = known.super or found.super
                table.join2(known.protocols, found.protocols)
                table.join2(known.properties, found.properties)
                table.join2(known.methods, found.methods)
                known.unavailable = known.unavailable or found.unavailable
            end
        end
    end, inside)
    for _, info in pairs(classes) do
        info.super = info.super or "NSObject"
        info.protocols = unique(info.protocols, function (item) return item end)
        info.properties = unique(info.properties, function (item) return item.name end)
        info.methods = unique(info.methods, function (item)
            return (item.class_method and "+" or "-") .. item.selector
        end)
    end
    return classes
end

local function property_named(classes, name, class_name)
    local current = class_name
    local seen = {}
    while current and classes[current] and not seen[current] do
        seen[current] = true
        for _, property in ipairs(classes[current].properties) do
            if property.name == name and not property.unavailable then
                return property, current
            end
        end
        current = classes[current].super
    end
    return nil
end

local function adopts(classes, name, protocol)
    local current = name
    local seen = {}
    while current and classes[current] and not seen[current] do
        seen[current] = true
        for _, adopted in ipairs(classes[current].protocols) do
            if adopted == protocol then
                return true
            end
        end
        current = classes[current].super
    end
    return false
end

local function plain_init_unavailable(classes, name)
    local current = name
    local seen = {}
    while current and classes[current] and not seen[current] do
        seen[current] = true
        for _, method in ipairs(classes[current].methods) do
            if method.selector == "init" and not method.class_method then
                return method.unavailable
            end
        end
        current = classes[current].super
    end
    return false
end

local function refusal(classes, name, known)
    local info = classes[name]
    if info.unavailable then
        return "unavailable on iOS"
    end
    for _, protocol in ipairs(info.protocols) do
        if not PROTOCOLS[protocol] then
            return "adopts " .. protocol
        end
    end
    if plain_init_unavailable(classes, info.super) then
        return "its superclass " .. info.super .. " has no plain initializer for [super init]"
    end
    for _, method in ipairs(info.methods) do
        if not method.unavailable then
            if method.class_method then
                return "class method " .. method.selector
            end
            if string.sub(method.selector, 1, 4) ~= "init" then
                return "instance method " .. method.selector
            end
            for _, param in ipairs(method.params) do
                local property, owner = property_named(classes, param.name, name)
                if property == nil then
                    return "initializer " .. method.selector .. " takes " .. param.name .. ", which is no property"
                end
                if owner ~= name and property.readonly then
                    return "initializer " .. method.selector .. " sets " .. param.name .. ", which " .. owner .. " declares read only"
                end
            end
        end
    end
    return nil
end

local function initializer_text(classes, name, method)
    local labels = labels_of(method.selector)
    local parts = {}
    for index, label in ipairs(labels) do
        table.insert(parts, label .. ":(" .. method.params[index].type .. ")" .. method.params[index].name)
    end
    local head = #labels == 0 and "- (instancetype)init" or ("- (instancetype)" .. table.concat(parts, " "))
    local lines = {head, "{", "    if ((self = [super init])) {"}
    for _, param_info in ipairs(method.params) do
        local param = param_info.name
        local property, owner = property_named(classes, param, name)
        if owner == name then
            if property.copy then
                table.insert(lines, "        _" .. property.name .. " = [" .. param .. " copy];")
            else
                table.insert(lines, "        _" .. property.name .. " = " .. param .. ";")
            end
        else
            table.insert(lines, "        self." .. property.name .. " = " .. param .. ";")
        end
    end
    table.insert(lines, "    }")
    table.insert(lines, "    return self;")
    table.insert(lines, "}")
    return table.concat(lines, "\n")
end

local function class_text(classes, name)
    local lines = {"@implementation " .. name, ""}
    local function add(block)
        table.insert(lines, block)
        table.insert(lines, "")
    end
    for _, method in ipairs(classes[name].methods) do
        if string.sub(method.selector, 1, 4) == "init" and not method.unavailable then
            add(initializer_text(classes, name, method))
        end
    end
    if adopts(classes, name, "NSSecureCoding") then
        add("+ (BOOL)supportsSecureCoding\n{\n    return YES;\n}")
        add("- (instancetype)initWithCoder:(NSCoder *)coder\n{\n    if ((self = [super init]))\n        revenant_intents_decode(self, coder);\n    return self;\n}")
        add("- (void)encodeWithCoder:(NSCoder *)coder\n{\n    revenant_intents_encode(self, coder);\n}")
    end
    if adopts(classes, name, "NSCopying") then
        local allocation = "[[self class] allocWithZone:zone]"
        if not plain_init_unavailable(classes, name) then
            allocation = "[" .. allocation .. " init]"
        end
        add("- (id)copyWithZone:(NSZone *)zone\n{\n    " .. name .. " *copy = " .. allocation .. ";\n    revenant_intents_copy(copy, self);\n    return copy;\n}")
    end
    add("- (BOOL)isEqual:(id)other\n{\n    if (other == self)\n        return YES;\n    if (![other isMemberOfClass:[" .. name .. " class]])\n        return NO;\n    return revenant_intents_equal(self, other, [" .. name .. " class]);\n}")
    add("- (NSUInteger)hash\n{\n    return revenant_intents_hash(self, [" .. name .. " class]);\n}")
    lines[#lines] = "@end"
    return table.concat(lines, "\n")
end

function category_only(lines, scoped)
    local classes, categories = {}, {}
    for _, line in ipairs(lines) do
        local name = string.match(line, "^@implementation ([%w_]+)%s*{?%s*$")
        if name then
            classes[name] = true
        end
    end
    for _, line in ipairs(scoped) do
        local name = string.match(line, "^@implementation ([%w_]+)%s*%(")
        if name then
            categories[name] = true
        end
    end
    local only = {}
    for name in pairs(categories) do
        if not classes[name] then
            only[name] = true
        end
    end
    return only
end

function model(text, prefix, known)
    local classes = classes_of(text, prefix)
    local names = {}
    for name in pairs(classes) do
        table.insert(names, name)
    end
    table.sort(names)
    local accepted, rejected = {}, {}
    local changed = true
    while changed do
        changed = false
        for _, name in ipairs(names) do
            if not accepted[name] and not rejected[name] and not known[name] then
                local super = classes[name].super
                local ready = super == "NSObject" or known[super] or accepted[super]
                if ready then
                    local reason = refusal(classes, name, known)
                    if reason then
                        rejected[name] = reason
                    else
                        accepted[name] = true
                    end
                    changed = true
                end
            end
        end
    end
    for _, name in ipairs(names) do
        if not accepted[name] and not rejected[name] and not known[name] then
            rejected[name] = "its superclass " .. classes[name].super .. " is not generated"
        end
    end
    local generated, blocks = {}, {}
    for _, name in ipairs(names) do
        if accepted[name] then
            table.insert(generated, name)
            table.insert(blocks, class_text(classes, name))
        end
    end
    local source = "#pragma clang diagnostic ignored \"-Wobjc-designated-initializers\"\n\n" .. table.concat(blocks, "\n\n") .. "\n"
    return {generated = generated, rejected = rejected, source = #generated > 0 and source or ""}
end
