import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

@main
struct TipKitMacrosPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        ParameterMacro.self,
    ]
}
