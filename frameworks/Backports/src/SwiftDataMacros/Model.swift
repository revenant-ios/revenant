import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct ModelConstraint {
    let schemaName: String
    let argumentText: String
    let isIndex: Bool
}

func modelConstraints(of model: ClassDeclSyntax) -> [ModelConstraint] {
    var constraints: [ModelConstraint] = []
    for member in model.memberBlock.members {
        guard let macro = member.decl.as(MacroExpansionDeclSyntax.self) else { continue }
        let macroName = macro.macroName.text
        guard macroName == "Unique" || macroName == "Index" else { continue }
        let type = macro.genericArgumentClause?.arguments.first?.argument.trimmedDescription ?? "Self"
        let arguments = macro.arguments.map { $0.expression.trimmedDescription }.joined(separator: ", ")
        constraints.append(ModelConstraint(
            schemaName: macroName == "Index" ? "SwiftData.Schema.Index<\(type)>(\(arguments))" : "SwiftData.Schema.Unique<\(type)>(\(arguments))",
            argumentText: arguments,
            isIndex: macroName == "Index"))
    }
    return constraints.filter { $0.isIndex } + constraints.filter { !$0.isIndex }
}

func modelClass(_ declaration: some DeclGroupSyntax) throws -> ClassDeclSyntax {
    guard let model = declaration.as(ClassDeclSyntax.self) else {
        throw MacroExpansionErrorMessage("@Model can only be applied to a class; \(declarationKind(declaration)) is not supported")
    }
    return model
}

func modelMembers(of model: ClassDeclSyntax) throws -> [ModelProperty] {
    var properties: [ModelProperty] = []
    for member in model.memberBlock.members {
        guard let variable = member.decl.as(VariableDeclSyntax.self) else { continue }
        properties.append(contentsOf: try persistedProperties(of: variable))
    }
    return properties
}

public struct PersistentModelMacro: MemberMacro, MemberAttributeMacro, ExtensionMacro {
    private static let qualifiedConformances = [
        "Observable": "Observation.Observable",
        "PersistentModel": "SwiftData.PersistentModel",
    ]

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let model = try modelClass(declaration)
        let name = model.name.trimmedDescription
        let properties = try modelMembers(of: model)
        let constraints = modelConstraints(of: model)
        let entries = properties.map { property in
            "SwiftData.Schema.PropertyMetadata(name: \"\(property.name)\", keypath: \\\(name).\(property.name), "
                + "defaultValue: \(property.initializer ?? "nil"), metadata: \(property.metadata ?? "nil"))"
        } + constraints.map { constraint in
            let schema = constraint.isIndex ? "SwiftData.Schema.Index" : "SwiftData.Schema.Unique"
            return "SwiftData.Schema.PropertyMetadata(name: \"\(schema)\", keypath: \\SwiftData.Schema.encodingVersion, "
                + "defaultValue: nil, metadata: \(constraint.schemaName))"
        }
        let isFinal = model.modifiers.contains { $0.name.tokenKind == .keyword(.final) }
        let initializer = isFinal ? "init" : "required init"
        let assignments = properties.map { "_\($0.name) = _SwiftDataNoType()" }.joined(separator: "\n")
        let members: [String] = [
            "private var _$backingData: any SwiftData.BackingData<\(name)> = \(name).createBackingData()",
            """
            public var persistentBackingData: any SwiftData.BackingData<\(name)> {
                get { return _$backingData }
                set { _$backingData = newValue }
            }
            """,
            """
            class var schemaMetadata: [SwiftData.Schema.PropertyMetadata] {
                return [
                \(entries.joined(separator: ",\n"))
                ]
            }
            """,
            """
            \(initializer)(backingData: any SwiftData.BackingData<\(name)>) {
                \(assignments)
                self.persistentBackingData = backingData
            }
            """,
            "private let _$observationRegistrar = Observation.ObservationRegistrar()",
            """
            internal nonisolated func access<_M>(keyPath: KeyPath<\(name), _M>) {
                _$observationRegistrar.access(self, keyPath: keyPath)
            }
            """,
            """
            internal nonisolated func withMutation<_M, _MR>(keyPath: KeyPath<\(name), _M>, _ mutation: () throws -> _MR) rethrows -> _MR {
                try _$observationRegistrar.withMutation(of: self, keyPath: keyPath, mutation)
            }
            """,
            "struct _SwiftDataNoType {}",
        ]
        return members.map { "\(raw: $0)" }
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        guard let variable = member.as(VariableDeclSyntax.self) else { return [] }
        let properties = try persistedProperties(of: variable)
        guard let property = properties.first else { return [] }
        guard properties.count == 1 else {
            throw MacroExpansionErrorMessage("a persisted property of a @Model class is declared one per var: split the declaration that names several properties")
        }
        let macro: AttributeSyntax = property.transformable ? "@_TransformablePersistedProperty" : "@_PersistedProperty"
        return [macro]
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        return protocols.map { conformance in
            let name = conformance.trimmedDescription.split(separator: ".").last.map(String.init) ?? ""
            let written = Self.qualifiedConformances[name].map { "nonisolated " + $0 } ?? conformance.trimmedDescription
            let extensionDeclaration: DeclSyntax = """
                extension \(raw: type.trimmedDescription): \(raw: written) {}
                """
            return extensionDeclaration.cast(ExtensionDeclSyntax.self)
        }
    }
}
