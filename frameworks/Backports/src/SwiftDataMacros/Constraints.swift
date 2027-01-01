import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct UniqueConstraintsMacro: DeclarationMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try requireInsideModel(context, "#Unique")
        return []
    }
}

public struct IndexMacro: DeclarationMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try requireInsideModel(context, "#Index")
        return []
    }
}
