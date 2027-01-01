import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct AttributePropertyMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try requireInsideModel(context, "@Attribute")
        _ = try requireVariable(declaration, "@Attribute")
        return []
    }
}

public struct RelationshipPropertyMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try requireInsideModel(context, "@Relationship")
        _ = try requireVariable(declaration, "@Relationship")
        return []
    }
}

public struct TransientPropertyMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try requireInsideModel(context, "@Transient")
        _ = try requireVariable(declaration, "@Transient")
        return []
    }
}

public struct PersistedPropertyMacro: PeerMacro, AccessorMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let property = try storedDeclaration(declaration, "@_PersistedProperty")
        return [storage(for: property)]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        let property = try storedDeclaration(declaration, "@_PersistedProperty")
        return accessors(for: property, getter: "getValue", setter: "setValue")
    }
}

public struct TransformablePersistedPropertyMacro: PeerMacro, AccessorMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let property = try storedDeclaration(declaration, "@_TransformablePersistedProperty")
        return [storage(for: property)]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        let property = try storedDeclaration(declaration, "@_TransformablePersistedProperty")
        return accessors(for: property, getter: "getTransformableValue", setter: "setTransformableValue")
    }
}

private func storage(for property: ModelProperty) -> DeclSyntax {
    let placeholder: String
    if property.isOptional {
        placeholder = "_SwiftDataNoType?"
    } else if property.initializer != nil {
        placeholder = "_SwiftDataNoType = _SwiftDataNoType()"
    } else {
        placeholder = "_SwiftDataNoType"
    }
    return "private var _\(raw: property.name): \(raw: placeholder)"
}

private func accessors(for property: ModelProperty, getter: String, setter: String) -> [AccessorDeclSyntax] {
    let name = property.name
    return [
        """
        @storageRestrictions(accesses: _$backingData, initializes: _\(raw: name))
        init(initialValue) {
            _$backingData.\(raw: setter)(forKey: \\.\(raw: name), to: initialValue)
            _\(raw: name) = _SwiftDataNoType()
        }
        """,
        """
        get {
            _$observationRegistrar.access(self, keyPath: \\.\(raw: name))
            return self.\(raw: getter)(forKey: \\.\(raw: name))
        }
        """,
        """
        set {
            _$observationRegistrar.withMutation(of: self, keyPath: \\.\(raw: name)) {
                self.\(raw: setter)(forKey: \\.\(raw: name), to: newValue)
            }
        }
        """,
    ]
}
