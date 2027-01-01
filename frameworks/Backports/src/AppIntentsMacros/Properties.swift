import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct EntityPropertyDeclaration {
    let name: String
    let type: String
    let isAsync: Bool
    let throwsError: Bool
}

func entityPropertyDeclaration(_ declaration: some DeclSyntaxProtocol, _ form: String) throws -> EntityPropertyDeclaration {
    guard let variable = declaration.as(VariableDeclSyntax.self) else {
        throw MacroExpansionErrorMessage("\(form) is for a property of an app entity, and this declaration is not one")
    }
    guard variable.bindings.count == 1, let binding = variable.bindings.first else {
        throw MacroExpansionErrorMessage("\(form) is for one property per declaration: split the declaration that names several properties")
    }
    guard let identifier = binding.pattern.as(IdentifierPatternSyntax.self) else {
        throw MacroExpansionErrorMessage("\(form) needs a property with a plain name, and \(binding.pattern.trimmedDescription) is not one")
    }
    let name = identifier.identifier.text
    guard let annotation = binding.typeAnnotation?.type else {
        throw MacroExpansionErrorMessage("\(form) needs a type annotation: \(name) has none")
    }
    guard let accessors = binding.accessorBlock else {
        throw MacroExpansionErrorMessage("\(form) is for a computed property; \(name) is stored")
    }
    switch accessors.accessors {
    case .getter:
        return EntityPropertyDeclaration(name: name, type: annotation.trimmedDescription, isAsync: false, throwsError: false)
    case .accessors(let list):
        guard list.allSatisfy({ $0.accessorSpecifier.tokenKind == .keyword(.get) }), let getter = list.first else {
            throw MacroExpansionErrorMessage("\(form) is read only; \(name) has a setter or an observer")
        }
        return EntityPropertyDeclaration(name: name, type: annotation.trimmedDescription,
                                         isAsync: getter.effectSpecifiers?.asyncSpecifier != nil,
                                         throwsError: getter.effectSpecifiers?.throwsClause != nil)
    }
}

func enclosingTypeName(_ context: some MacroExpansionContext, _ form: String) throws -> String {
    for node in context.lexicalContext.reversed() {
        guard node.asProtocol(DeclGroupSyntax.self) != nil, let named = node.asProtocol(NamedDeclSyntax.self) else { continue }
        return named.name.trimmedDescription
    }
    throw MacroExpansionErrorMessage("\(form) is for a property of a type")
}

func entityPropertyArguments(_ node: AttributeSyntax) -> String {
    guard case .argumentList(let arguments)? = node.arguments, !arguments.isEmpty else { return "" }
    let written = arguments.map { argument -> String in
        let label = argument.label.map { $0.text + ": " } ?? ""
        return label + argument.expression.trimmedDescription
    }
    return written.joined(separator: ", ") + ", "
}

func entityPropertyForm(_ node: AttributeSyntax) throws -> String {
    let spelled = node.attributeName.trimmedDescription
    guard spelled == "ComputedProperty" || spelled == "DeferredProperty" else {
        throw MacroExpansionErrorMessage("\(spelled) is not an entity property macro of AppIntents")
    }
    return "@" + spelled
}

public struct EntityPropertyMacro: PeerMacro, AccessorMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let form = try entityPropertyForm(node)
        let property = try entityPropertyDeclaration(declaration, form)
        let enclosing = try enclosingTypeName(context, form)
        let arguments = entityPropertyArguments(node)
        let initializer: DeclSyntax
        if form == "@ComputedProperty" {
            if property.isAsync {
                throw MacroExpansionErrorMessage("@ComputedProperty is for a synchronous getter; \(property.name) is async, use @DeferredProperty")
            }
            initializer = """
                var _\(raw: property.name) = EntityProperty<\(raw: property.type)>(identifier: "\(raw: property.name)", \(raw: arguments)getter: \\\(raw: enclosing).\(raw: property.name))
                """
        } else {
            if !property.isAsync {
                throw MacroExpansionErrorMessage("@DeferredProperty is for an async getter; \(property.name) is synchronous, use @ComputedProperty")
            }
            let call = property.throwsError ? "try await" : "await"
            initializer = """
                var _\(raw: property.name) = EntityProperty<\(raw: property.type)>(identifier: "\(raw: property.name)", \(raw: arguments)asyncGetter: { (entity: Self) in \(raw: call) entity.\(raw: property.name) })
                """
        }
        let projection: DeclSyntax = """
            var $\(raw: property.name): EntityProperty<\(raw: property.type)> {
                _\(raw: property.name)
            }
            """
        return [initializer, projection]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        _ = try entityPropertyDeclaration(declaration, try entityPropertyForm(node))
        return []
    }
}
