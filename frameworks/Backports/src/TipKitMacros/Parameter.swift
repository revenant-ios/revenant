import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct TipParameter {
    let name: String
    let type: String
    let initializer: String
    let isStatic: Bool
}

func parameter(of declaration: some DeclSyntaxProtocol) throws -> TipParameter {
    guard let variable = declaration.as(VariableDeclSyntax.self) else {
        throw MacroExpansionErrorMessage("@Parameter is for a stored property of a Tip, and this declaration is not one")
    }
    guard variable.bindings.count == 1, let binding = variable.bindings.first else {
        throw MacroExpansionErrorMessage("@Parameter is for one property per declaration: split the declaration that names several properties")
    }
    guard let identifier = binding.pattern.as(IdentifierPatternSyntax.self) else {
        throw MacroExpansionErrorMessage("@Parameter needs a property with a plain name, and \(binding.pattern.trimmedDescription) is not one")
    }
    let name = identifier.identifier.text
    if binding.accessorBlock != nil {
        throw MacroExpansionErrorMessage("@Parameter is for a stored property; \(name) is computed or observed")
    }
    if variable.bindingSpecifier.tokenKind == .keyword(.let) {
        throw MacroExpansionErrorMessage("@Parameter is for a var; \(name) is declared let")
    }
    guard let annotation = binding.typeAnnotation?.type else {
        throw MacroExpansionErrorMessage("@Parameter needs a type annotation: \(name) has none")
    }
    guard let initializer = binding.initializer?.value else {
        throw MacroExpansionErrorMessage("@Parameter needs an initial value: \(name) has none")
    }
    let isStatic = variable.modifiers.contains { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }
    return TipParameter(name: name, type: annotation.trimmedDescription, initializer: initializer.trimmedDescription,
                        isStatic: isStatic)
}

func parameterOptions(_ node: AttributeSyntax) -> String? {
    guard case .argumentList(let arguments)? = node.arguments, !arguments.isEmpty else { return nil }
    return arguments.map { $0.expression.trimmedDescription }.joined(separator: ", ")
}

public struct ParameterMacro: PeerMacro, AccessorMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let property = try parameter(of: declaration)
        let name = property.name
        let prefix = property.isStatic ? "+" : "-"
        let options = parameterOptions(node).map { ", " + $0 } ?? ""
        let modifiers = property.isStatic ? "static nonisolated(unsafe) var" : "var"
        let peer: DeclSyntax = """
            \(raw: modifiers) $\(raw: name): Tips.Parameter<\(raw: property.type)> = Tips.Parameter(Self.self, "\(raw: prefix)\(raw: name)", \(raw: property.initializer)\(raw: options))
            """
        return [peer]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        let property = try parameter(of: declaration)
        let name = property.name
        return [
            """
            get {
                $\(raw: name).wrappedValue
            }
            """,
            """
            set {
                $\(raw: name).wrappedValue = newValue
            }
            """,
        ]
    }
}
