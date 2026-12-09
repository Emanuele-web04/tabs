# Tabs

[![Tabs demo](demo.gif)](demo.mp4)

A SwiftUI tab bar built on the real iOS 26 Liquid Glass lens. Under the hood it is a `UISegmentedControl`, so the pill and the glass are the system's own, not an imitation. Tabs are icon-only unless you turn on labels. The API reads like SwiftUI's `TabView`. You can tap a tab, drag the lens, or hold a tab to bring the lens to it. Any tab can have a long-press menu that you open, browse and pick from in one continuous touch.

## Requirements

- iOS 26 or later. Every type is marked `@available(iOS 26.0, *)`, so apps with a lower deployment target can wrap it in `if #available(iOS 26.0, *)`.
- Swift 6. The code compiles with or without `MainActor` default isolation.
- iPhone. Portrait is the only orientation that has been tested.

## Installation

This fork of [sunniekapar/tabs](https://github.com/sunniekapar/tabs) is a Swift package. Add it in Xcode with **File › Add Package Dependencies…**, or in `Package.swift`:

```swift
.package(url: "https://github.com/Emanuele-web04/tabs.git", exact: "0.1.3")
```

and `import Tabs`. The package's iOS 18 floor only lets lower deployment targets link it; every type still needs iOS 26.

Compared with upstream it adds `tabsBar(_:)`, to hide the bar on pushed screens, `tabsBarLeadingInset(_:)`, to centre it beside a sidebar, and `Tab.badge(_:accessibilityValue:)`.

The glass is drawn at up to 120Hz, and the bar follows it frame by frame. On ProMotion iPhones the app is capped at 60Hz unless its Info.plist contains:

```xml
<key>CADisableMinimumFrameDurationOnPhone</key>
<true/>
```

`INFOPLIST_KEY_CADisableMinimumFrameDurationOnPhone` in build settings is silently ignored, so put the key in an actual Info.plist file.

The VoiceOver action is titled "Open menu" and is looked up in your app's string catalog.

## Usage

```swift
import SwiftUI

enum AppTab: Hashable {
    case home, files, profile
}

struct ContentView: View {
    @State private var tab = AppTab.home

    var body: some View {
        Tabs.Root(selection: $tab) {
            Tabs.Tab("Home", image: .home, selectedImage: .homeFill, value: .home) {
                HomeView()
            }
            Tabs.Tab("Files", systemImage: "folder", value: .files) {
                FilesView()
            }
            .contextMenu {
                Button("New folder", systemImage: "folder.badge.plus") { newFolder() }
                Button("New file", systemImage: "doc.badge.plus") { newFile() }
            }
            Tabs.Tab("Profile", systemImage: "person", value: .profile) {
                ProfileView()
            }
        }
    }
}
```

Without a `selection`, `Tabs.Root` keeps its own, starting on the first tab. React to changes with `.onChange(of: tab)`, as with `TabView`.

Use `Tabs.Root` as the root of the screen. It fills the window, ignores safe areas, and extends every tab's bottom safe area to the top of the bar. The bar sits 10pt into the home indicator area, so it's closer to the bottom edge than the safe area alone would put it, and at least 8pt above the edge on screens without one.

## Anatomy

```
Tabs.Root                       the tabs, their content and the bar
└─ Tabs.Tab                     one tab: label, icons, value
   ├─ { content }               its panel
   └─ .contextMenu { Button … } its menu items (optional)
indicator                       the glass pill, drawn by the system
```

- A tab's content is built the first time the tab is shown, then kept.
- Choosing a menu item closes the menu.

## API

### `Tabs.Root<Value: Hashable>`

| Initializer | Description |
| --- | --- |
| `init(selection: Binding<Value>, content:)` | Shows the tab whose `value` equals `selection`. If none matches, the first tab is shown. |
| `init(content:)` | Keeps its own selection, starting on the first tab. |

`content` is a `@Tabs.Builder<Value>` closure that supports `if`, `if`/`else` and `for`.

Style modifiers go through the environment, like `.tint`: apply them to the `Root` or any view that contains it, in any order.

| Modifier | Default | Description |
| --- | --- | --- |
| `tabSpacing(_ spacing: CGFloat)` | 82 | Distance between the centres of neighbouring tabs. |
| `tabSize(width:height:)` | 68 × 44 | Size of each tab. The pill is drawn 2pt inside it on every side, the system lens's own inset, so the default pill is 64 × 40. |
| `indicatorColor(_ color: Color)` | Black at 7% (white at 11% in dark mode) | Colour of the resting pill. The default is see-through, so content under the bar tints it. |
| `iconTint(_ tint: Color, selected: Color)` | `secondaryLabel`, `label` | Colours for SF Symbols and template images. Images with their own colours are drawn as they are. Cut-outs in a selected image should be transparent rather than painted in the pill's colour, because the pill is see-through. |
| `tabLabels(_ visibility: Visibility)` | `.hidden` | `.visible` shows each tab's label under its icon, laid out like the system tab bar: 10pt text, Medium, Semibold when selected. Unless set, the tabs are 86pt apart and each tab is 84 × 58. |
| `holdDelay(_ delay: Duration)` | 0.15 s, like a scroll view's touch delay | How long a finger has to stay on a tab before the lens comes to it. Quicker touches are taps. |
| `menuDelay(_ delay: Duration)` | 0.5 s, like a long press | How long a finger rests on a tab before its menu opens. |
| `stretchReduction(_ amount: CGFloat)` | 0, the system's stretch | How much of the system's stretch of the moving lens is removed. 0 keeps the system's stretch, 1 keeps the lens rigid. |

| `tabsBar(_ visibility: Visibility)` | `.visible` | `.hidden` slides the bar away and gives its room back to the content's safe area, for example while a tab has a screen pushed. Like the other modifiers it goes on the `Root` or a view containing it, so drive it from state such as the navigation path. |
| `tabsBarLeadingInset(_ inset: CGFloat)` | 0 | Centres the bar in the width left after `inset` from the leading edge, for example beside an iPad sidebar. Changes animate. |

Changing the number of tabs, `tabSpacing` or `tabSize` rebuilds the bar.

Each tab needs its own `value`. Debug builds assert this.

### `Tabs.Tab<Value: Hashable>`

| Member | Description |
| --- | --- |
| `init(_ title: LocalizedStringResource, systemImage: String, selectedSystemImage: String? = nil, value:content:)` | An SF Symbol at 19pt medium, coloured by `iconTint`. When selected it uses the symbol's `.fill` variant if there is one, like the system tab bar, unless you pass `selectedSystemImage`. |
| `init(_ title: LocalizedStringResource, image: ImageResource, selectedImage: ImageResource? = nil, value:content:)` | An image from an asset catalog. |
| `init(_ title: LocalizedStringResource, image: String, selectedImage: String? = nil, value:content:)` | An image from an asset catalog, by name. |
| `init(_ title: LocalizedStringResource, uiImage: UIImage, selectedUIImage: UIImage? = nil, value:content:)` | Any image, drawn at its own size. |
| `badge(_ color: Color?, accessibilityValue:) -> Tab` | An 8pt dot at the top-right of the icon, in `color`; `nil` removes it. VoiceOver reads `accessibilityValue` after the tab's label. |
| `contextMenu(menuItems:) -> Tab` | The menu that opens when a finger rests on the tab. Each `Button` inside becomes a row. |

Without a selected image, the tab uses the same image in both states. VoiceOver reads the title, and `tabLabels(.visible)` shows it.

### `Tabs.Builder<Value: Hashable>`

The result builder behind `tabs:`. You don't use it directly.

## Design decisions

**The system lens, not a copy.** The bar is a `UISegmentedControl` with blank segments. The component draws its own icons around and inside the control's lens, so taps keep the system's glide, glass and flex. Segments are as wide as the pill plus 4pt (the system lens is always 4pt smaller than its segment). A clear divider image as wide as the gap does the spacing, which avoids transforming the lens.

**One icon per tab.** Each tab's icon is drawn once, filled where the glass is and outlined where it isn't. The glass edge cuts the icon cleanly, and a tab never shows both its fill and its outline. While a menu is open, the raised tab's icon rides up and down with the glass, and its place in the bar stays empty.

**Taps stay native.** A touch only takes over the lens after `holdDelay`, so quick taps get the system's own spring glide. A touch that starts on another tab and slides straight away takes the lens along under the finger, the way the system tab bar does. The component never moves the selection under a finger, because that would fight the glass drag.

**Content hosting.** Tab content lives in a `UITabBarController` with its own bar hidden. Each tab has its own `UIHostingController`. Its content is built the first time the tab is shown, and kept with its state after that. Only the selected tab is in the window, so the others get `onDisappear`, stop their tasks and animations, and release their layers. App state changes reach a hidden tab only when it is shown again. The bar's height goes into `additionalSafeAreaInsets`, so scroll views, the keyboard and the content's own bars leave room for it, in SwiftUI and UIKit alike.

**The bar is isolated from content.** The bar sits in its own hosting controller above the content. Touches that miss it pass through to the content. Tab items and menus are worked out once per set of tabs, and menu state is an `@Observable` object. Moving the lens or opening a menu therefore never re-evaluates any tab's content. When a menu opens on an unselected tab, that tab's content is swapped in after the menu has finished opening, unless the finger picked a row.

**A custom menu, in one touch.** `UIContextMenuInteraction` cancels the control's touch and can't hand the finger back to the bar, so the menu is custom. How the finger is read:

- **No menu open.** Resting on a tab for `menuDelay` opens its menu. Drifting more than 10pt, or moving onto another tab, restarts the wait.
- **Menu open.** No movement on that tab closes the menu. Above the bar, the finger is in the menu and highlights rows as it moves; the top row stays held for 44pt above it. Below the bar counts as on the bar. Back on the bar, once the finger is 12pt past the midpoint to another tab, the menu closes and the finger drags the lens again.

Every touch on an open menu, whether on the panel or on the raised lens, is handled by the bar, so there is only one touch path. The panel takes no touches of its own, and VoiceOver activates its buttons directly. A tap anywhere else, including on the bar, only closes the menu. All panels are built with the bar and only shown or hidden, so opening one builds nothing.

**Apple's numbers, mostly.** The raised lens is 1.15× the pill, centred 34pt above the bar. The row highlight is a capsule at 14% opacity. The panel leans towards a finger past its edge with scroll-view-edge resistance, up to 12pt. The dim is 20% black. The raise uses a 0.3s spring with 0.3 bounce when the lens is still. If the lens is still gliding or stretched, it uses 0.4s with no bounce, because the extra flex would otherwise overshoot the glass past its icon.

**Keep the system's flex.** While the lens is raised, the system's flex behaviour stays attached. Removing it freezes its update link until the lens settles, and the lens then has no stretch for about 1.3s after a menu closes.

**Degrades without the lens.** If a future iOS no longer has the lens view, the bar still shows the resting pill and filled icons for the selected tab.

**Accessibility.** VoiceOver reads the control's segments. Each segment is labelled with its tab's label, and tabs with a menu get an "Open menu" action.

## Known limitations

- **Private view hierarchy.** The component finds the system lens and its parts by class name and inserts its own views among them. A future iOS release can break it.
- **VoiceOver.** Activating a menu row with VoiceOver leaves the menu open. A menu opened with VoiceOver raises a flat, dimmed pill rather than glass, because there is no touch to lift the glass.
- **Fast flicks into a menu.** A fast flick into a menu can show slight refraction or overshoot. The system flexes the lens in a way the component can't read back.
- **Touches below the bar.** A touch that starts below the bar's 44pt height doesn't reach it.
- **One finger.** The bar handles one touch at a time.
- **Fixed layout.** Tabs are icon-only, the menu panel is 250pt wide, and the bar's size comes from `tabSpacing` and `tabSize` rather than from the screen width.
- **Content closures.** Every tab's content closure runs whenever the view that contains `Tabs.Root` re-renders.

## License

MIT. See [LICENSE](LICENSE). Free to use. Credit is appreciated but not required.
