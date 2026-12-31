import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

@main
struct SwiftDataMacrosPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        PersistentModelMacro.self,
        PersistentModelActorMacro.self,
        AttributePropertyMacro.self,
        RelationshipPropertyMacro.self,
        TransientPropertyMacro.self,
        PersistedPropertyMacro.self,
        TransformablePersistedPropertyMacro.self,
        UniqueConstraintsMacro.self,
        IndexMacro.self,
    ]
}
