# Features

A retained node tree over UIKit views, with a reconciler, a layout engine of its own and a scheduler that re-renders
only what changed. The areas below are exercised by tests and by rendered scenarios; the full ledger — what is
implemented, what is deliberately ignored and why, what is simplified — is in [`ledger.md`](ledger.md),
which the build does not check.

| Area | What there is |
| --- | --- |
| Description and state | `View`, `ViewBuilder`, `@State`, `@Binding`, `@ObservedObject`, `@StateObject`, `@EnvironmentObject`, `@Environment`, `@AppStorage`, `@FocusState`, `@GestureState`, `@FetchRequest` (over Core Data) |
| Layout | stacks, `ZStack`, `Grid`, lazy stacks and grids (inside a scroll view they make a row when it is scrolled to and keep its state after, as `List` does), `ScrollView`, `GeometryReader`, alignment guides, the `Layout` protocol with a persistent cache and animatable layouts |
| Controls and text | `Text` (concatenation, styles), `Button`, `Toggle`, `TextField`, `Slider`, `Stepper`, `Picker`, `DatePicker`, `List`, `Form`, `Table`, `Menu`, `Label`, `ProgressView`, `Canvas` |
| Navigation and presentation | `NavigationView`, `NavigationStack`, `NavigationSplitView`, `TabView`, sheets, every form of `alert` and `confirmationDialog`, search |
| Gestures | typed gesture engine: `map`, `updating` with `@GestureState`, `sequenced`, `exclusively`, `simultaneously`, custom gestures through `body` |
| Animation | `withAnimation`, `repeatForever`, transitions, `matchedGeometryEffect`; the `animatableData` of custom shapes, geometry effects, view modifiers and layouts is interpolated frame by frame |
| Graphics | `Shape` and `Path` (trim, stroke, relative arcs), gradients, `GeometryEffect`, `ProjectionTransform` |
| Bridges | `UIViewRepresentable`, `UIViewControllerRepresentable`, `UIHostingController` |
| Accessibility | labels, values, traits, containers built from `accessibilityChildren`, sort priority, VoiceOver focus |

## The look of iOS 6

An application states what a control is, and the control is drawn the way iOS 6 draws it. A control iOS 6 has is the system's
own. A control it lacks is drawn in its style: gradients, a gloss, an edge and a shadow, never a flat shape.

- **Symbols.** `Image(systemName:)` shows the icon of the running system where iOS 6 has one: the bar button set in a
  navigation bar or a toolbar, the tab bar set in a tab bar. The icon is read from UIKit at run time and is not part
  of this repository. The other names are drawn by `SymbolGlyphs`: white in a bar, in the text colour in content.
- **Bars.** A word or a symbol in `toolbar` is the bar's own `UIBarButtonItem`: a word has the bar's border, a
  confirming one is blue. A badge on a bar button is not shown. `.background(.bar)` is a `UIToolbar`.
- **Segmented picker.** The bar style of `UISegmentedControl`, 30 points high.
- **Text fields.** A field in a grouped list has no border; elsewhere it has the rounded one. `UISearchBar` keeps its own
  text alignment.
- **Rows.** A row that holds one line or one control is 44 points high; taller content keeps a margin of 11 points above and
  below.
- **Search tokens.** Pills in the style of the recipients in Mail, in a strip under the search field.
- **Sheets.** On an iPhone a sheet is a card with the bars of iOS 6. It is not full screen, because an application may leave the
  swipe down as the only way to close it.
- **Status bar.** The content starts under it. When it is hidden or shown again, the root view takes the new height.
