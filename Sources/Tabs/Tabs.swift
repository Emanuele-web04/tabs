import SwiftUI

@available(iOS 26.0, *)
public enum Tabs {}

@available(iOS 26.0, *)
extension Tabs {
    public struct Root<Value: Hashable>: View {
        private let controlled: Binding<Value>?
        @State private var uncontrolled: Value?
        private let tabs: [Tab<Value>]
        private let items: [TabsBar.Item]
        private let menus: [AnyView?]
        @Environment(\.tabsStyle) private var style
        @Environment(\.tabsBarHidden) private var barHidden
        @Environment(\.tabsBarLeadingInset) private var leadingInset

        @State private var menu = TabsMenu()

        public init(selection: Binding<Value>, @Builder<Value> content: () -> [Tab<Value>]) {
            self.init(controlled: selection, tabs: content())
        }

        public init(@Builder<Value> content: () -> [Tab<Value>]) {
            self.init(controlled: nil, tabs: content())
        }

        private init(controlled: Binding<Value>?, tabs: [Tab<Value>]) {
            self.controlled = controlled
            assert(!tabs.isEmpty, "A Tabs.Root needs at least one Tabs.Tab.")
            assert(Set(tabs.map(\.value)).count == tabs.count, "Each Tabs.Tab in a Tabs.Root needs its own value.")
            self.tabs = tabs
            items = tabs.map(\.item)
            menus = tabs.map(\.menu)
        }

        public var body: some View {
            let selection = controlled ?? Binding { uncontrolled ?? tabs[0].value } set: { uncontrolled = $0 }
            let selected = tabs.firstIndex { $0.value == selection.wrappedValue }
            TabsContainer(tabs: tabs, selection: selected ?? 0, barHidden: barHidden) {
                TabsBar(items: items, style: style, menu: menu,
                        selection: Binding { selected ?? 0 } set: {
                            let value = tabs[$0].value
                            guard value != selection.wrappedValue else { return }
                            selection.wrappedValue = value
                        })
                    .id([CGFloat(tabs.count), style.spacing, style.tabSize.width, style.tabSize.height])
                    .frame(maxWidth: .infinity)
                    .padding(.leading, leadingInset)
                    .animation(.smooth, value: leadingInset)
            }
            .ignoresSafeArea()
            .overlay { TabsMenuPanel(menu: menu, rows: menus, style: style) }
            .onChange(of: selection.wrappedValue) {
                if menu.shown != selected { menu.show(nil) }
            }
        }
    }
}

@available(iOS 26.0, *)
private struct TabsContainer<Value: Hashable, Bar: View>: UIViewControllerRepresentable {
    let tabs: [Tabs.Tab<Value>]
    let selection: Int
    let barHidden: Bool
    @ViewBuilder let bar: Bar

    func makeUIViewController(context: Context) -> TabsController<Value> {
        TabsController()
    }

    func updateUIViewController(_ controller: TabsController<Value>, context: Context) {
        controller.show(tabs, selected: selection, bar: bar)
        controller.setBarHidden(barHidden)
    }
}

@available(iOS 26.0, *)
private final class TabsController<Value: Hashable>: UIViewController {
    private let bar = UIHostingController(rootView: AnyView(EmptyView()))
    private let tabs = UITabBarController()
    private var content: [Value: AnyView] = [:]
    private var hosts: [Value: TabsPanelHost] = [:]

    override func loadView() {
        let view = TabsRootView()
        view.bar = bar.view
        view.content = tabs.view
        self.view = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tabs.mode = .tabBar
        tabs.isTabBarHidden = true
        bar.view.backgroundColor = .clear
        addChild(tabs)
        addChild(bar)
        for view in [tabs.view!, bar.view!] {
            view.frame = self.view.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        }
        [tabs.view!, bar.view!].forEach(view.addSubview)
        tabs.didMove(toParent: self)
        bar.didMove(toParent: self)
    }

    /// From the bottom of the screen to the top of the bar.
    private var barHeight: CGFloat = 0
    private var barHidden = false

    /// The content's bottom safe area ends at the top of the bar. The system
    /// already counts the home indicator's area, so only the rest is added.
    /// A hidden bar gives the content the whole height.
    private func setBarHeight(_ height: CGFloat) {
        barHeight = height
        tabs.additionalSafeAreaInsets.bottom = barHidden ? 0 : max(height - view.safeAreaInsets.bottom, 0)
    }

    /// Slides the bar below the screen's edge and out of touch, or back.
    func setBarHidden(_ hidden: Bool) {
        guard hidden != barHidden else { return }
        barHidden = hidden
        bar.view.isUserInteractionEnabled = !hidden
        let change = { [self] in
            bar.view.alpha = hidden ? 0 : 1
            bar.view.transform = hidden ? CGAffineTransform(translationX: 0, y: barHeight) : .identity
            setBarHeight(barHeight)
        }
        if view.window == nil { change() } else { UIView.animate(springDuration: 0.35, bounce: 0, animations: change) }
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        setBarHeight(barHeight)
    }

    func show(_ tabs: [Tabs.Tab<Value>], selected: Int, bar: some View) {
        // The reader stays inside the safe area so it can read the home
        // indicator's height; the bar inside it reaches the screen's edge.
        self.bar.rootView = AnyView(GeometryReader { proxy in
            bar
                // 10pt into the home indicator's area, and at least 8pt above
                // the edge on screens without one.
                .padding(.bottom, max(proxy.safeAreaInsets.bottom - 10, 8))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [weak self] in self?.setBarHeight($0) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(edges: .bottom)
        }
        // The keyboard covers the bar, as it covers the system tab bar.
        .ignoresSafeArea(.keyboard))
        content = Dictionary(tabs.map { ($0.value, $0.content) }) { $1 }
        for (value, host) in hosts { host.show(content[value] ?? AnyView(EmptyView())) }
        if self.tabs.tabs.map({ $0.userInfo as? Value }) != tabs.map(\.value) {
            hosts = hosts.filter { content[$0.key] != nil }
            self.tabs.tabs = tabs.enumerated().map { index, tab in
                let item = UITab(title: tab.item.title, image: nil, identifier: "\(index)") { [unowned self] _ in
                    host(for: tab.value)
                }
                item.userInfo = tab.value
                return item
            }
        }
        guard self.tabs.tabs.indices.contains(selected) else { return }
        let tab = self.tabs.tabs[selected]
        if self.tabs.selectedTab !== tab { self.tabs.selectedTab = tab }
    }

    private func host(for value: Value) -> TabsPanelHost {
        if let host = hosts[value] { return host }
        let host = TabsPanelHost(rootView: content[value] ?? AnyView(EmptyView()))
        hosts[value] = host
        return host
    }
}

@available(iOS 26.0, *)
private final class TabsRootView: UIView {
    weak var bar: UIView?
    weak var content: UIView?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let view = super.hitTest(point, with: event)
        guard view === bar, let content else { return view }
        // SwiftUI's host can answer a repeat hit test for the same touch with itself rather than
        // the control inside it, so the control is asked directly before the touch passes through.
        if let control = bar.flatMap(Self.control(in:)) {
            let local = convert(point, to: control)
            if control.point(inside: local, with: event) { return control.hitTest(local, with: event) ?? control }
        }
        return content.hitTest(convert(point, to: content), with: event)
    }

    private static func control(in view: UIView) -> TabsControl? {
        if let control = view as? TabsControl { return control }
        for subview in view.subviews { if let control = control(in: subview) { return control } }
        return nil
    }
}

@available(iOS 26.0, *)
private final class TabsPanelHost: UIHostingController<AnyView> {
    private var waiting: AnyView?

    func show(_ content: AnyView) {
        if viewIfLoaded?.window != nil { rootView = content } else { waiting = content }
    }

    override func viewWillAppear(_ animated: Bool) {
        if let waiting { rootView = waiting; self.waiting = nil }
        super.viewWillAppear(animated)
    }
}

@available(iOS 26.0, *)
extension EnvironmentValues {
    @Entry var tabsStyle = TabsBar.Style()
    @Entry var tabsBarHidden = false
    @Entry var tabsBarLeadingInset: CGFloat = 0
}

@available(iOS 26.0, *)
public extension View {
    func tabSpacing(_ spacing: CGFloat) -> some View { tabsStyle { $0.customSpacing = spacing } }

    func tabSize(width: CGFloat, height: CGFloat) -> some View { tabsStyle { $0.customTabSize = CGSize(width: width, height: height) } }

    func indicatorColor(_ color: Color) -> some View { tabsStyle { $0.pillColor = UIColor(color) } }

    func iconTint(_ tint: Color, selected: Color) -> some View {
        tabsStyle { $0.tint = UIColor(tint); $0.selectedTint = UIColor(selected) }
    }

    func tabLabels(_ visibility: Visibility) -> some View { tabsStyle { $0.labels = visibility == .visible } }

    func holdDelay(_ delay: Duration) -> some View { tabsStyle { $0.holdDelay = delay } }

    func menuDelay(_ delay: Duration) -> some View { tabsStyle { $0.menuDelay = delay } }

    func stretchReduction(_ amount: CGFloat) -> some View { tabsStyle { $0.stretchReduction = amount } }

    /// Hides the bar (a pushed screen that takes the whole height) or shows it again. The content's
    /// bottom safe area follows: it ends at the top of a shown bar, at the home indicator otherwise.
    func tabsBar(_ visibility: Visibility) -> some View { environment(\.tabsBarHidden, visibility == .hidden) }

    /// Centres the bar in the width that's left after `inset` from the leading edge, for
    /// example beside a sidebar. Changes animate.
    func tabsBarLeadingInset(_ inset: CGFloat) -> some View { environment(\.tabsBarLeadingInset, inset) }

    private func tabsStyle(_ change: @escaping (inout TabsBar.Style) -> Void) -> some View {
        transformEnvironment(\.tabsStyle, transform: change)
    }
}

@available(iOS 26.0, *)
extension Tabs {
    public struct Tab<Value: Hashable> {
        let value: Value
        var item: TabsBar.Item
        let content: AnyView
        var menu: AnyView?

        public init(_ title: LocalizedStringResource, systemImage: String, selectedSystemImage: String? = nil,
                    value: Value, @ViewBuilder content: () -> some View) {
            let size = UIImage.SymbolConfiguration(pointSize: 19, weight: .medium)
            let image = UIImage(systemName: systemImage, withConfiguration: size) ?? UIImage()
            let selected = UIImage(systemName: selectedSystemImage ?? systemImage + ".fill", withConfiguration: size) ?? image
            self.init(title, uiImage: image, selectedUIImage: selected, value: value, content: content)
        }

        public init(_ title: LocalizedStringResource, image: ImageResource, selectedImage: ImageResource? = nil,
                    value: Value, @ViewBuilder content: () -> some View) {
            self.init(title, uiImage: UIImage(resource: image), selectedUIImage: selectedImage.map { UIImage(resource: $0) },
                      value: value, content: content)
        }

        public init(_ title: LocalizedStringResource, image: String, selectedImage: String? = nil,
                    value: Value, @ViewBuilder content: () -> some View) {
            let normal = UIImage(named: image) ?? UIImage()
            self.init(title, uiImage: normal, selectedUIImage: selectedImage.flatMap { UIImage(named: $0) },
                      value: value, content: content)
        }

        public init(_ title: LocalizedStringResource, uiImage: UIImage, selectedUIImage: UIImage? = nil,
                    value: Value, @ViewBuilder content: () -> some View) {
            self.value = value
            item = TabsBar.Item(title: String(localized: title), image: uiImage, selectedImage: selectedUIImage ?? uiImage)
            self.content = AnyView(content())
        }

        /// A dot at the top-right of the tab's icon, in `color`; nil removes it. VoiceOver reads
        /// `accessibilityValue` with the tab's label.
        public func badge(_ color: Color?, accessibilityValue: LocalizedStringResource? = nil) -> Tab {
            var copy = self
            copy.item.badge = color.map { UIColor($0) }
            copy.item.badgeValue = color == nil ? nil : accessibilityValue.map { String(localized: $0) }
            return copy
        }

        public func contextMenu(@ViewBuilder menuItems: () -> some View) -> Tab {
            var copy = self
            copy.menu = AnyView(menuItems())
            copy.item.hasMenu = true
            return copy
        }
    }

    @resultBuilder
    public enum Builder<Value: Hashable> {
        public static func buildExpression(_ tab: Tab<Value>) -> [Tab<Value>] { [tab] }
        public static func buildBlock(_ tabs: [Tab<Value>]...) -> [Tab<Value>] { tabs.flatMap { $0 } }
        public static func buildOptional(_ tabs: [Tab<Value>]?) -> [Tab<Value>] { tabs ?? [] }
        public static func buildEither(first tabs: [Tab<Value>]) -> [Tab<Value>] { tabs }
        public static func buildEither(second tabs: [Tab<Value>]) -> [Tab<Value>] { tabs }
        public static func buildArray(_ tabs: [[Tab<Value>]]) -> [Tab<Value>] { tabs.flatMap { $0 } }
    }
}

@available(iOS 26.0, *)
@MainActor @Observable
final class TabsMenu {
    private(set) var shown: Int?
    private(set) var held: Namespace.ID?
    private(set) var lean: [Int: CGSize] = [:]
    @ObservationIgnored var frames: [Int: CGRect] = [:]
    @ObservationIgnored var rows: [Namespace.ID: (tab: Int, frame: CGRect, action: () -> Void)] = [:]

    func show(_ tab: Int?) {
        guard shown != tab else { return }
        if let tab {
            if let held, rows[held]?.tab == tab { self.held = nil }
            lean[tab] = nil
        }
        withAnimation(.spring(duration: 0.3, bounce: tab == nil ? 0 : 0.3)) { shown = tab }
    }

    func drag(to point: CGPoint?) {
        guard let shown else { return }
        var row: Namespace.ID?
        var out = CGSize.zero
        if let point {
            let rows = rows.filter { $0.value.tab == shown }
            let frame = frames[shown] ?? .zero
            let top = rows.values.lazy.map(\.frame.minY).min() ?? 0
            let y = point.y - frame.minY
            let inside = CGPoint(x: point.x - frame.minX, y: y < top && y > top - 44 ? top : y)
            row = rows.first { $0.value.frame.contains(inside) }?.key
            let edge = frame.insetBy(dx: 8, dy: 8)
            out = CGSize(width: min(point.x - edge.minX, 0) + max(point.x - edge.maxX, 0),
                         height: min(point.y - edge.minY, 0))
        }
        if held != row { held = row }
        func resisted(_ distance: CGFloat) -> CGFloat { (1 - 1 / (abs(distance) * 0.55 / 12 + 1)) * 12 * (distance < 0 ? -1 : 1) }
        let lean = CGSize(width: resisted(out.width), height: resisted(out.height))
        if lean != self.lean[shown] ?? .zero { withAnimation(.spring(duration: 0.25, bounce: 0.25)) { self.lean[shown] = lean } }
    }

    func drop(choosing: Bool = true) {
        if choosing, let held, let row = rows[held], row.tab == shown { return row.action() }
        drag(to: nil)
    }
}

@available(iOS 26.0, *)
private struct TabsMenuPanel: View {
    let menu: TabsMenu
    let rows: [AnyView?]
    let style: TabsBar.Style
    @Namespace private var space
    @Namespace private var stage

    var body: some View {
        GeometryReader { area in
            if let tab = menu.shown {
                let lens = regrabArea(tab, in: area.size).offsetBy(dx: area.frame(in: .global).minX, dy: area.frame(in: .global).minY)
                let holes = [lens, menu.frames[tab] ?? .zero]
                GeometryReader { screen in
                    let origin = screen.frame(in: .global).origin
                    Color.clear
                        .contentShape(Hole(holes: holes.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) }), eoFill: true)
                        .onTapGesture { menu.show(nil) }
                }
                .ignoresSafeArea()
            }
            ForEach(rows.indices, id: \.self) { tab in
                if let rows = rows[tab] { panel(tab, rows, in: area.size, at: area.frame(in: .global).origin) }
            }
        }
        .allowsHitTesting(menu.shown != nil)
        .sensoryFeedback(.impact(weight: .medium), trigger: menu.shown) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: menu.held) { _, new in new != nil }
    }

    private func regrabArea(_ tab: Int, in area: CGSize) -> CGRect {
        let x = area.width / 2 + (CGFloat(tab) - CGFloat(rows.count - 1) / 2) * style.spacing
        let top = style.tabSize.height / 2 + style.raisedOffset + style.pillSize.height * style.raisedScale / 2
        return CGRect(x: x - style.spacing / 2, y: area.height - top, width: style.spacing, height: top)
    }

    private nonisolated struct Hole: Shape {
        var holes: [CGRect]
        func path(in rect: CGRect) -> Path {
            var path = Path(rect)
            holes.forEach { path.addRect($0) }
            return path
        }
    }

    private func panel(_ tab: Int, _ rows: AnyView, in area: CGSize, at origin: CGPoint) -> some View {
        let open = menu.shown == tab
        let lean = menu.lean[tab] ?? .zero
        let stage = stage
        let x = area.width / 2 + (CGFloat(tab) - CGFloat(self.rows.count - 1) / 2) * style.spacing
        let width = style.pillSize.width * style.raisedScale
        let top = style.tabSize.height / 2 + style.raisedOffset + style.pillSize.height * style.raisedScale / 2
        return VStack(alignment: .leading, spacing: 0) { rows }
            .buttonStyle(TabsMenuRow(menu: menu, tab: tab, space: space))
            .padding(.vertical, 8)
            .frame(width: 250)
            .background(alignment: .topLeading) {
                if let row = menu.held.flatMap({ menu.rows[$0] }), row.tab == tab {
                    Capsule().fill(.primary.opacity(0.14))
                        .frame(width: row.frame.width - 20, height: row.frame.height - 4)
                        .offset(x: row.frame.minX + 10, y: row.frame.minY + 2)
                }
            }
            .animation(.snappy(duration: 0.2), value: menu.held)
            .coordinateSpace(.named(space))
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
            .accessibilityAction(.escape) { menu.show(nil) }
            .scaleEffect(x: 1 + 0.0045 * lean.height + 0.0025 * abs(lean.width), y: 1 - 0.0025 * lean.height)
            .offset(lean)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(stage)).offsetBy(dx: origin.x, dy: origin.y) } action: { menu.frames[tab] = $0 }
            .padding(.leading, min(max(x < area.width / 2 ? x - width / 2 : x + width / 2 - 250, 16), area.width - 266))
            .padding(.bottom, top + 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .coordinateSpace(.named(stage))
            .scaleEffect(open ? 1 : 0.2, anchor: UnitPoint(x: x / area.width, y: 1 - top / area.height))
            .opacity(open ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(!open)
    }
}

@available(iOS 26.0, *)
private struct TabsMenuRow: PrimitiveButtonStyle {
    let menu: TabsMenu
    let tab: Int
    let space: Namespace.ID
    @Namespace private var id

    func makeBody(configuration: Configuration) -> some View {
        let run = {
            menu.show(nil)
            configuration.trigger()
        }
        Button(role: configuration.role, action: run) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { menu.rows[id] = (tab, $0, run) }
        .onDisappear { menu.rows[id] = nil }
    }
}
