# AppIntents macros: the plugin

**Status: the entity property macros are built.** `revenant@appintents-macros` (`packages/a/appintents-macros`) builds
`AppIntentsMacros`, the host plugin, from `frameworks/Backports/src/AppIntentsMacros`. It expands `@ComputedProperty` and
`@DeferredProperty`, which are declared with the SDK's own signatures in `frameworks/Backports/src/AppIntents/Remaining.swift`
under the type name the SDK uses, `EntityPropertyMacro`. `revenant@appintents` names the plugin as a host dependency.

The other macros of AppIntents are not built: `@AppEntity(schema:)`, `@AppIntent(schema:)`, `@AppEnum(schema:)`,
`@AssistantEntity`, `@AssistantEnum`, `@AssistantIntent(schema:)` and `#UnionValue`. `frameworks/Backports/src/AppIntentsMacros/Schema.swift`
is an earlier draft of the schema macros; the plugin does not compile it, and it has not been checked against the SDK.

The plugin is a host executable that a device compile loads with `-load-plugin-executable`, and it is built with CMake
against `revenant@swift-syntax`, as `revenant@swift-data-macros` is. Its `CompilerPlugin` entry point is compiled from the
pinned swift-syntax source tree.

## What the plugin expands

| macro | form | expansion |
| --- | --- | --- |
| `@ComputedProperty` | a read-only synchronous computed property with a type annotation | `var _x = EntityProperty<T>(identifier: "x", <arguments>, getter: \Type.x)` and `var $x: EntityProperty<T> { _x }` |
| `@DeferredProperty` | a read-only computed property whose getter is `async`, with or without `throws` | the same pair, with `asyncGetter: { (entity: Self) in [try] await entity.x }` |

The arguments (`title:`, `indexingKey:`, `customIndexingKey:`) are passed to `EntityProperty` as written, in the order written.

Refused, each as a compile error that names the form:

- a stored property under either macro (`@ComputedProperty is for a computed property; x is stored`);
- an `async` getter under `@ComputedProperty`, and a synchronous getter under `@DeferredProperty`, with the macro to use instead;
- a setter or an observer, because an entity property is read only;
- a property without a type annotation, or a declaration with several properties;
- a declaration that is not a property of a type.

## Checked

The sample in `frameworks/Backports/tests/AppIntentsMacros` (an `AppEntity` with all four property forms) compiles with the plugin
and with Apple's AppIntents against the macOS SDK, and both print the same `title.key` and `isOptional` for each property. The four
refusal cases in `frameworks/Backports/tests/AppIntentsMacros/unsupported` are refused with the named messages. The host suite is
`appintents_macros_test` (in `tests/toolchain`). Checked by running the same commands the suite runs; the suite itself has not yet
run under `xmake test`, because the installed host copy of swift-syntax predates the recipe that keeps its sources (see the SwiftData
docs), so `revenant@appintents-macros` does not install until that copy is rebuilt.

## Not verified

- The backport's `EntityProperty` (in `frameworks/Backports/src/AppIntents`) is not checked against the expansion. The AppIntents module
  does not build for armv7 here, so the expansion is checked against Apple's module only.
- The schema and union macros above are not built, so a program that uses them fails with the compiler's own error for an undeclared
  or unresolved macro.
