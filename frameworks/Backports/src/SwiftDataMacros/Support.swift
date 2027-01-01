import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct ModelProperty {
    let name: String
    let isOptional: Bool
    let initializer: String?
    let metadata: String?
    let transformable: Bool
}

func declarationKind(_ declaration: some DeclGroupSyntax) -> String {
    if declaration.is(StructDeclSyntax.self) { return "a struct" }
    if declaration.is(EnumDeclSyntax.self) { return "an enum" }
    if declaration.is(ClassDeclSyntax.self) { return "a class" }
    if declaration.is(ActorDeclSyntax.self) { return "an actor" }
    if declaration.is(ProtocolDeclSyntax.self) { return "a protocol" }
    return "this declaration"
}

func attribute(named name: String, in attributes: AttributeListSyntax) -> AttributeSyntax? {
    for element in attributes {
        guard case .attribute(let attribute) = element else { continue }
        let spelled = attribute.attributeName.trimmedDescription
        if spelled == name || spelled == "SwiftData." + name {
            return attribute
        }
    }
    return nil
}

func argumentText(_ attribute: AttributeSyntax) -> String? {
    guard case .argumentList(let arguments)? = attribute.arguments, !arguments.isEmpty else { return nil }
    return arguments.trimmedDescription
}

func isTransformable(_ attribute: AttributeSyntax) -> Bool {
    guard case .argumentList(let arguments)? = attribute.arguments else { return false }
    return arguments.contains { argument in
        let callee = argument.expression.as(FunctionCallExprSyntax.self)?.calledExpression ?? argument.expression
        return callee.as(MemberAccessExprSyntax.self)?.declName.baseName.text == "transformable"
    }
}

func isInsideModel(_ context: some MacroExpansionContext) -> Bool {
    context.lexicalContext.contains { node in
        guard let declaration = node.as(ClassDeclSyntax.self) else { return false }
        return attribute(named: "Model", in: declaration.attributes) != nil
    }
}

func requireInsideModel(_ context: some MacroExpansionContext, _ form: String) throws {
    guard isInsideModel(context) else {
        throw MacroExpansionErrorMessage("\(form) can only be used on a property of a @Model class")
    }
}

func requireVariable(_ declaration: some DeclSyntaxProtocol, _ form: String) throws -> VariableDeclSyntax {
    guard let variable = declaration.as(VariableDeclSyntax.self) else {
        throw MacroExpansionErrorMessage("\(form) can only be applied to a stored property")
    }
    return variable
}

func propertyName(of binding: PatternBindingSyntax, _ form: String) throws -> String {
    guard let identifier = binding.pattern.as(IdentifierPatternSyntax.self) else {
        throw MacroExpansionErrorMessage("\(form) needs a property with a plain name, and \(binding.pattern.trimmedDescription) is not one")
    }
    return identifier.identifier.text
}

func isOptionalType(_ type: TypeSyntax?) -> Bool {
    guard let type else { return false }
    return type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
}

func persistedProperties(of variable: VariableDeclSyntax) throws -> [ModelProperty] {
    if variable.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }) {
        return []
    }
    let attributes = variable.attributes
    if attribute(named: "Transient", in: attributes) != nil {
        return []
    }
    let attributeNode = attribute(named: "Attribute", in: attributes)
    let relationshipNode = attribute(named: "Relationship", in: attributes)
    if variable.modifiers.contains(where: { $0.name.tokenKind == .keyword(.lazy) }) {
        throw MacroExpansionErrorMessage("a lazy property is not supported by @Model; a persisted property is stored, not computed on first use")
    }
    var properties: [ModelProperty] = []
    for binding in variable.bindings {
        let name = try propertyName(of: binding, "@Model")
        if let accessors = binding.accessorBlock {
            switch accessors.accessors {
            case .getter:
                if attributeNode != nil || relationshipNode != nil {
                    throw MacroExpansionErrorMessage("@Attribute and @Relationship are not supported on the computed property \(name); they are for stored properties")
                }
                continue
            case .accessors(let list):
                if list.contains(where: { $0.accessorSpecifier.tokenKind == .keyword(.willSet) || $0.accessorSpecifier.tokenKind == .keyword(.didSet) }) {
                    throw MacroExpansionErrorMessage("willSet and didSet are not supported on the persisted property \(name) of a @Model class")
                }
                if attributeNode != nil || relationshipNode != nil {
                    throw MacroExpansionErrorMessage("@Attribute and @Relationship are not supported on the computed property \(name); they are for stored properties")
                }
                continue
            }
        }
        if variable.bindingSpecifier.tokenKind == .keyword(.let) {
            throw MacroExpansionErrorMessage("a let property is not supported by @Model: \(name) must be declared var")
        }
        if attributeNode != nil && relationshipNode != nil {
            throw MacroExpansionErrorMessage("@Attribute and @Relationship both apply to \(name); a property is one or the other")
        }
        var metadata: String? = nil
        if let attributeNode {
            metadata = "SwiftData.Schema.Attribute(\(argumentText(attributeNode) ?? ""))"
        } else if let relationshipNode {
            metadata = "SwiftData.Schema.Relationship(\(argumentText(relationshipNode) ?? ""))"
        }
        properties.append(ModelProperty(
            name: name,
            isOptional: isOptionalType(binding.typeAnnotation?.type),
            initializer: binding.initializer?.value.trimmedDescription,
            metadata: metadata,
            transformable: attributeNode.map(isTransformable) ?? false))
    }
    return properties
}

func storedDeclaration(_ declaration: some DeclSyntaxProtocol, _ form: String) throws -> ModelProperty {
    let variable = try requireVariable(declaration, form)
    let properties = try persistedProperties(of: variable)
    guard let property = properties.first, properties.count == 1 else {
        throw MacroExpansionErrorMessage("\(form) is for one persisted stored property, and this declaration is not one")
    }
    return property
}
