import SwiftUI

@available(iOS 26.0, *)
struct TabsBar: UIViewRepresentable {
    struct Item: Equatable {
        var title: String
        var image: UIImage
        var selectedImage: UIImage
        var hasMenu = false
        /// A dot on the icon's top-right corner, and what VoiceOver reads for it.
        var badge: UIColor?
        var badgeValue: String?

        func labelled(_ tint: UIColor, selected selectedTint: UIColor, in traits: UITraitCollection) -> Item {
            var item = self
            item.image = Self.stack(image, title, tint.resolvedColor(with: traits), weight: .medium)
            item.selectedImage = Self.stack(selectedImage, title, selectedTint.resolvedColor(with: traits), weight: .semibold)
            return item
        }

        private static func stack(_ icon: UIImage, _ title: String, _ color: UIColor, weight: UIFont.Weight) -> UIImage {
            let template = icon.isSymbolImage || icon.renderingMode == .alwaysTemplate
            let text = NSAttributedString(string: title, attributes: [
                .font: UIFont.systemFont(ofSize: 10, weight: weight),
                .foregroundColor: template ? UIColor.black : color,
            ])
            let textSize = text.size()
            let size = CGSize(width: ceil(max(icon.size.width, textSize.width)), height: 54)
            let image = UIGraphicsImageRenderer(size: size).image { _ in
                icon.draw(at: CGPoint(x: (size.width - icon.size.width) / 2, y: 20 - icon.size.height / 2))
                text.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: 35))
            }
            return image.withRenderingMode(template ? .alwaysTemplate : .alwaysOriginal)
        }
    }

    struct Style: Equatable, Sendable {
        /// Set by `tabSpacing` and `tabSize`. Left unset, they follow the
        /// defaults, which are larger when the tabs have labels.
        var customSpacing: CGFloat?
        var customTabSize: CGSize?
        var labels = false
        /// See-through, so content under the bar tints the pill: #EDEDED
        /// over white, and darker over colour.
        var pillColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.11) : UIColor(white: 0, alpha: 0.07) }
        var tint = UIColor.secondaryLabel
        var selectedTint = UIColor.label
        var holdDelay = Duration.seconds(0.15)
        var menuDelay = Duration.seconds(0.5)
        var stretchReduction: CGFloat = 0
        var raisedScale: CGFloat = 1.15
        var raisedOffset: CGFloat = 34
        var menuDim: CGFloat = 0.2
        var restDrift: CGFloat = 10
        var menuLeave: CGFloat = 12
        var badgeSize: CGFloat = 8

        var spacing: CGFloat { customSpacing ?? (labels ? 86 : 82) }
        /// Each tab's segment. The system's lens, and the pill drawn with it,
        /// sits 2pt inside it on every side.
        var tabSize: CGSize { customTabSize ?? (labels ? CGSize(width: spacing - 2, height: 58) : CGSize(width: 68, height: 44)) }
        var pillSize: CGSize { CGSize(width: tabSize.width - 4, height: tabSize.height - 4) }
    }

    var items: [Item]
    var style: Style
    let menu: TabsMenu
    @Binding var selection: Int

    private var size: CGSize { CGSize(width: style.spacing * CGFloat(items.count), height: style.tabSize.height) }

    func makeCoordinator() -> TabsControl { TabsControl(self) }

    func makeUIView(context: Context) -> UIView {
        let control = context.coordinator
        control.selectedSegmentIndex = selection
        let bar = TabsBarView(frame: CGRect(origin: .zero, size: size))
        bar.control = control
        let margin = (style.spacing - style.tabSize.width) / 2
        bar.bounds.origin.x = -margin
        control.frame = bar.bounds.insetBy(dx: margin, dy: 0)
        [control.pill, control, control.resting].forEach(bar.addSubview)
        return bar
    }

    func updateUIView(_ bar: UIView, context: Context) {
        let control = context.coordinator
        control.bar = self
        control.raise(menu.shown)
        if !control.isTouched, !control.isSelecting, control.selectedSegmentIndex != selection { control.selectedSegmentIndex = selection }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? { size }
}

@available(iOS 26.0, *)
final class TabsBarView: UIView {
    weak var control: TabsControl?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let control else { return super.point(inside: point, with: event) }
        return control.point(inside: convert(point, to: control), with: event)
    }
}

@available(iOS 26.0, *)
final class TabsControl: UISegmentedControl {
    var bar: TabsBar {
        didSet { if (bar.items, bar.style) != (oldValue.items, oldValue.style) { show() } }
    }
    private var style: TabsBar.Style { bar.style }
    private var menu: TabsMenu { bar.menu }

    let pill = UIView()
    private let outlines = UIView()
    private let hole = UIView()
    private let dim = UIView()
    private let lifted = UIView()
    let resting = UIView()

    init(_ bar: TabsBar) {
        self.bar = bar
        super.init(items: bar.items.map { _ in UIImage() })
        bar.items.indices.forEach { setWidth(style.tabSize.width, forSegmentAt: $0) }
        let gap = CGSize(width: max(style.spacing - style.tabSize.width, 1), height: 1)
        setDividerImage(UIGraphicsImageRenderer(size: gap).image { _ in }, forLeftSegmentState: .normal, rightSegmentState: .normal, barMetrics: .default)
        selectedSegmentTintColor = .clear
        addAction(UIAction { [unowned self] _ in
            follow()
            self.bar.selection = selectedSegmentIndex
        }, for: .valueChanged)

        for view in [pill, outlines, dim, lifted, resting] {
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
        }
        [pill, hole, lifted, resting].forEach { $0.cornerConfiguration = .capsule() }
        lifted.clipsToBounds = true
        resting.clipsToBounds = true
        hole.layer.borderWidth = 1000
        dim.backgroundColor = .black
        dim.alpha = 0
        dim.frame = CGRect(x: -5000, y: -5000, width: 10000, height: 10000)
        [outlines, dim].forEach(addSubview)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in
            if self.style.labels { self.show() }
        }
        show()
    }

    required init?(coder: NSCoder) { fatalError() }

    private var icons: (outline: [UIImageView], lifted: [UIImageView], resting: [UIImageView]) = ([], [], [])

    private func show() {
        pill.backgroundColor = style.pillColor
        let items = style.labels ? bar.items.map { $0.labelled(style.tint, selected: style.selectedTint, in: traitCollection) } : bar.items
        func row(_ row: UIView, _ image: (TabsBar.Item) -> UIImage, tint: UIColor) -> [UIImageView] {
            row.tintColor = tint
            row.subviews.forEach { $0.removeFromSuperview() }
            return items.enumerated().map { tab, item in
                let icon = UIImageView(image: image(item))
                icon.center = CGPoint(x: centerX(of: tab), y: style.tabSize.height / 2)
                if let badge = item.badge { icon.addSubview(dot(badge, on: icon.bounds)) }
                row.addSubview(icon)
                return icon
            }
        }
        icons = (row(outlines, \.image, tint: style.tint), row(lifted, \.selectedImage, tint: style.selectedTint),
                 row(resting, \.selectedImage, tint: style.selectedTint))
        shown = nil
        setNeedsLayout()
    }

    /// Drawn on every copy of the icon (outline, lifted, resting), so it shows whichever is seen.
    private func dot(_ color: UIColor, on icon: CGRect) -> UIView {
        let side = style.badgeSize
        let dot = UIView(frame: CGRect(x: icon.maxX - side * 0.75, y: icon.minY - side * 0.25, width: side, height: side))
        dot.backgroundColor = color
        dot.cornerConfiguration = .capsule()
        return dot
    }

    private func centerX(of tab: Int) -> CGFloat { CGFloat(tab) * style.spacing + style.tabSize.width / 2 }

    private func tab(at x: CGFloat) -> Int {
        min(max(Int((x - centerX(of: 0)) / style.spacing + 0.5), 0), numberOfSegments - 1)
    }

    override var selectedSegmentIndex: Int { didSet { follow() } }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let superview else { return false }
        return superview.bounds.contains(superview.convert(point, from: self)) || regrabArea?.contains(point) == true
            || panelArea?.contains(point) == true
    }

    var panelArea: CGRect? {
        guard let tab = menu.shown, let frame = menu.frames[tab], window != nil else { return nil }
        return convert(frame, from: nil)
    }

    var regrabArea: CGRect? {
        guard let lens = raisedLens else { return nil }
        return CGRect(x: centerX(of: raisedTab) - style.spacing / 2, y: lens.minY, width: style.spacing, height: style.tabSize.height - lens.minY)
    }

    var raisedLens: CGRect? {
        guard raised != nil else { return nil }
        let size = CGSize(width: style.pillSize.width * style.raisedScale, height: style.pillSize.height * style.raisedScale)
        return CGRect(x: centerX(of: raisedTab) - size.width / 2, y: style.tabSize.height / 2 - style.raisedOffset - size.height / 2,
                      width: size.width, height: size.height)
    }

    private weak var lens: UIView?
    private weak var systemPill: UIView?
    private weak var backdrop: UIView?
    private var shown: (glass: CGRect, flat: CGFloat, lift: CGFloat)?
    private var stillFrames = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        for view in subviews where view is UIImageView { view.alpha = 0 }
        if lens == nil { lens = descendant(named: "_UILiquidLensView") }
        if let lens, let group = lens.superview {
            let views = group.subviews
            if views.firstIndex(of: outlines) ?? -1 < views.firstIndex(of: lens) ?? 0 {
                group.insertSubview(outlines, aboveSubview: lens)
                group.insertSubview(dim, aboveSubview: outlines)
            }
            if lifted.superview == nil { group.descendant(named: "UISegment")?.superview?.addSubview(lifted) }
        }
        for segment in lifted.superview?.subviews ?? [] where segment !== lifted {
            let tab = tab(at: segment.frame.midX)
            segment.accessibilityLabel = bar.items[tab].title
            segment.accessibilityValue = bar.items[tab].badgeValue
            let open = UIAccessibilityCustomAction(name: String(localized: "Open menu")) { [unowned self] _ in
                selectedSegmentIndex = tab
                bar.selection = tab
                menu.show(tab)
                return true
            }
            segment.accessibilityCustomActions = bar.items[tab].hasMenu ? [open] : nil
        }
        update()
    }

    private lazy var link: UIUpdateLink = {
        let link = UIUpdateLink(view: self)
        link.addAction(to: .afterCATransactionCommit) { [unowned self] link, _ in
            if update() {
                stillFrames = 0
                CATransaction.flush()
            } else {
                stillFrames += 1
                if stillFrames > 10 { link.isEnabled = false }
            }
        }
        link.requiresContinuousUpdates = true
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        return link
    }()

    private func follow() {
        stillFrames = 0
        link.isEnabled = true
    }

    @discardableResult
    private func update() -> Bool {
        let lift = CGFloat((dim.layer.presentation() ?? dim.layer).opacity) / style.menuDim
        var glass = CGRect(x: centerX(of: max(selectedSegmentIndex, 0)) - style.pillSize.width / 2, y: 2,
                           width: style.pillSize.width, height: style.pillSize.height)
        var flat: CGFloat = 1
        var moved = false
        var lowering = false
        if let lens, let group = lens.superview {
            let layer = lens.layer.presentation() ?? lens.layer
            let (seen, ours) = (layer.affineTransform(), lens.transform)
            let stretch = CGAffineTransform(a: seen.a / ours.a, b: 0, c: 0, d: seen.d / ours.d,
                                            tx: (seen.tx - ours.tx) / ours.a, ty: (seen.ty - ours.ty) / ours.d)
            lowering = lens.layer.animationKeys()?.contains { $0.hasPrefix("lower") } ?? false
            var shape = seen
            if !lowering {
                shape = drawn(stretch: stretch, of: layer, lift: lift)
                let wanted = CGAffineTransform(a: shape.a / stretch.a, b: 0, c: 0, d: shape.d / stretch.d,
                                               tx: shape.tx - stretch.tx * shape.a / stretch.a,
                                               ty: shape.ty - stretch.ty * shape.d / stretch.d)
                if wanted != ours {
                    lens.transform = wanted
                    moved = true
                }
            }
            let size = CGSize(width: layer.bounds.width * shape.a, height: layer.bounds.height * shape.d)
            glass = group.convert(CGRect(x: layer.position.x + shape.tx - size.width / 2, y: layer.position.y + shape.ty - size.height / 2,
                                         width: size.width, height: size.height), to: self)
            if systemPill == nil { systemPill = lens.subviews.first?.subviews.first { $0.backgroundColor != nil } }
            if let systemPill { flat = CGFloat((systemPill.layer.presentation() ?? systemPill.layer).opacity) }
            if backdrop?.superview == nil { backdrop = lens.descendant(named: "BackdropView") }
            backdrop?.isHidden = true
        }
        if !moved, let shown, shown == (glass, flat, lift) { return false }
        shown = (glass, flat, lift)

        for window in [pill, lifted, resting] {
            window.bounds = glass
            window.center = CGPoint(x: glass.midX, y: glass.midY)
        }
        let rise = lift > 0 ? max(style.tabSize.height / 2 - glass.midY, 0) : 0
        for tab in icons.outline.indices {
            let y = style.tabSize.height / 2 - (tab == raisedTab && !lowering ? rise : 0)
            [icons.outline[tab], icons.lifted[tab], icons.resting[tab]].forEach { $0.center.y = y }
        }
        pill.alpha = flat
        resting.isHidden = flat < 0.5
        let cut = flat >= 0.5 || lift > 0
        if (outlines.mask != nil) != cut { outlines.mask = cut ? hole : nil }
        hole.frame = glass.insetBy(dx: -hole.layer.borderWidth, dy: -hole.layer.borderWidth)
        return true
    }

    private func drawn(stretch: CGAffineTransform, of layer: CALayer, lift: CGFloat) -> CGAffineTransform {
        let kept = (1 - style.stretchReduction) * (1 - min(lift, 1))
        let over = min(lift * 2, 1)
        let raised = CGSize(width: style.pillSize.width * style.raisedScale / layer.bounds.width,
                            height: style.pillSize.height * style.raisedScale / layer.bounds.height)
        return CGAffineTransform(a: (1 + (stretch.a - 1) * kept) * (1 + (raised.width - 1) * lift), b: 0, c: 0,
                                 d: (1 + (stretch.d - 1) * kept) * (1 + (raised.height - 1) * lift),
                                 tx: stretch.tx * kept + (centerX(of: raisedTab) - layer.position.x) * over,
                                 ty: stretch.ty * kept - style.raisedOffset * lift)
    }

    private var raisedTab = 0
    private var raised: Int?
    private var openedAt: CFTimeInterval = 0
    private var selecting: Task<Void, Error>?
    var isSelecting: Bool { selecting != nil }

    func raise(_ tab: Int?) {
        guard tab != raised else { return }
        let opens = raised == nil
        raised = tab
        if let tab {
            raisedTab = tab
            if opens { openedAt = CACurrentMediaTime() }
            if isTouched { offset = nil }
            if let lens, let keys = lens.layer.animationKeys()?.filter({ $0.hasPrefix("lower") }), !keys.isEmpty {
                lens.transform = (lens.layer.presentation() ?? lens.layer).affineTransform()
                keys.forEach(lens.layer.removeAnimation)
                for icon in icons.outline + icons.lifted + icons.resting { icon.layer.removeAnimation(forKey: "lower") }
            }
        } else {
            lower()
        }
        if opens != (tab == nil) {
            let gentle = tab != nil && isMoving
            UIView.animate(springDuration: gentle ? 0.4 : 0.3, bounce: tab == nil || gentle ? 0 : 0.3, options: .allowUserInteraction) {
                dim.alpha = tab == nil ? 0 : style.menuDim
            }
        }
        follow()
    }

    private var isMoving: Bool {
        guard let lens else { return false }
        let now = lens.layer.presentation() ?? lens.layer, seen = now.affineTransform(), ours = lens.transform
        return abs(now.position.x - lens.layer.position.x) > 0.5 || abs(seen.a / ours.a - 1) > 0.02 || abs(seen.d / ours.d - 1) > 0.02
    }

    private func lower() {
        guard let lens else { return }
        let lands = press?.isDown != true
        if let press, !press.isDown {
            super.touchesCancelled(press.touches, with: press.event)
            self.press = nil
        }
        let raised = lens.transform
        lens.transform = .identity
        let animations = [("translation.x", raised.tx, 0.4, 0.15), ("translation.y", raised.ty, 0.3, 0),
                          ("scale.x", raised.a, 0.3, 0), ("scale.y", raised.d, 0.3, 0)].map { path, from, duration, bounce in
            let animation = CASpringAnimation(perceptualDuration: duration, bounce: bounce)
            animation.keyPath = "transform." + path
            animation.fromValue = from
            animation.duration = animation.settlingDuration
            return animation
        }
        let landed = animations.map(\.duration).max() ?? 0
        for animation in animations {
            if lands { animation.duration = landed }
            lens.layer.add(animation, forKey: "lower " + (animation.keyPath?.dropFirst("transform.".count) ?? ""))
        }
        let rest = style.tabSize.height / 2
        for icon in [icons.outline, icons.lifted, icons.resting].compactMap({ $0.indices.contains(raisedTab) ? $0[raisedTab] : nil }) {
            let fall = animations[1].copy() as! CASpringAnimation
            fall.keyPath = "position.y"
            fall.isAdditive = true
            fall.fromValue = icon.center.y - rest
            fall.toValue = 0
            icon.center.y = rest
            icon.layer.add(fall, forKey: "lower")
        }
    }

    private var press: (touches: Set<UITouch>, event: UIEvent?, isDown: Bool)?
    var isTouched: Bool { press?.isDown == true }
    private var holdTimer: Task<Void, Error>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let point = touches.first?.location(in: self) else { return }
        if inMenu == nil, press?.isDown != true,
           let closes = panelArea?.contains(point) == true ? false : regrabArea?.contains(point) == true ? true : nil {
            inMenu = (touches, event, closes)
            menu.drag(to: point.y < raisedLens?.minY ?? 0 ? touches.first?.location(in: nil) : nil)
            return
        }
        guard press == nil else { return }
        press = (touches, event, true)
        (offset, downX) = (0, point.x)
        dragging = tab(at: point.x) == selectedSegmentIndex
        tell(touches) { super.touchesBegan(touches, with: event) }
        follow()
        rest(at: point)
        holdTimer = Task {
            try await Task.sleep(for: style.holdDelay)
            guard !dragging, let x = touches.first?.location(in: self).x, tab(at: x) != selectedSegmentIndex else { return }
            grab(tab(at: x))
        }
    }

    private var dragging = false
    private var downX: CGFloat = 0

    private var inMenu: (touches: Set<UITouch>, event: UIEvent?, closes: Bool)?

    private func regrab(_ touches: Set<UITouch>, _ event: UIEvent?) {
        selecting?.cancel()
        selecting = nil
        if let press { super.touchesCancelled(press.touches, with: press.event) }
        selectedSegmentIndex = raisedTab
        press = (touches, event, true)
        (told, offset, dragging) = (centerX(of: raisedTab), nil, true)
        tell(touches) { super.touchesBegan(touches, with: event) }
        leaveMenu()
    }

    private func leaveMenu() {
        menu.show(nil)
        offset = told - (lens?.center.x ?? told)
    }

    private func grab(_ tab: Int, underFinger: Bool = false) {
        guard let press else { return }
        dragging = true
        super.touchesCancelled(press.touches, with: press.event)
        selectedSegmentIndex = tab
        tell(press.touches) { super.touchesBegan(press.touches, with: press.event) }
        if underFinger { offset = told - centerX(of: tab) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        if let inMenu {
            let top = raisedLens?.minY ?? 0
            guard let tab = menu.shown, point.y >= top, abs(point.x - centerX(of: tab)) > style.spacing / 2 + style.menuLeave else {
                return menu.drag(to: point.y < top ? touch.location(in: nil) : nil)
            }
            self.inMenu = nil
            regrab(inMenu.touches, inMenu.event)
        }
        if !dragging, isTouched, abs(point.x - downX) > style.restDrift {
            holdTimer?.cancel()
            grab(tab(at: point.x), underFinger: true)
        }
        if let tab = menu.shown, point.y >= 0, abs(point.x - centerX(of: tab)) > style.spacing / 2 + style.menuLeave { leaveMenu() }
        tell(touches) { super.touchesMoved(touches, with: event) }
        follow()
        if menu.shown != nil {
            menu.drag(to: point.y < 0 ? touch.location(in: nil) : nil)
        } else if tab(at: restX) != tab(at: point.x) || abs(point.x - restX) > style.restDrift {
            rest(at: point)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, event, cancelled: false) }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, event, cancelled: true) }

    private func finish(_ touches: Set<UITouch>, _ event: UIEvent?, cancelled: Bool) {
        if let inMenu {
            self.inMenu = nil
            if cancelled { return menu.drag(to: nil) }
            menu.drop()
            if inMenu.closes { menu.show(nil) }
            return
        }
        guard isTouched else { return }
        press?.isDown = false
        holdTimer?.cancel()
        menuTimer?.cancel()
        follow()
        if let tab = menu.shown {
            selectedSegmentIndex = tab
            let picks = !cancelled && menu.held.flatMap { menu.rows[$0] }?.tab == tab
            let opening = openedAt + 0.35 - CACurrentMediaTime()
            if picks || opening <= 0 {
                bar.selection = tab
            } else {
                selecting = Task {
                    defer { selecting = nil }
                    try await Task.sleep(for: .seconds(opening))
                    bar.selection = tab
                }
            }
            menu.drop(choosing: !cancelled)
            return
        }
        press = nil
        if cancelled {
            super.touchesCancelled(touches, with: event)
            selectedSegmentIndex = bar.selection
        } else {
            tell(touches) { super.touchesEnded(touches, with: event) }
            bar.selection = selectedSegmentIndex
        }
    }

    private var told: CGFloat = 0
    private var offset: CGFloat? = 0
    private var telling: (now: CGPoint, before: CGPoint, x: CGFloat)?

    private func tell(_ touches: Set<UITouch>, _ call: () -> Void) {
        guard let touch = touches.first, let window else { return call() }
        let now = touch.location(in: window)
        let x = offset.map { super.convert(now, from: window).x + $0 } ?? told
        telling = (now, touch.previousLocation(in: window), x)
        call()
        telling = nil
        told = x
    }

    override func convert(_ point: CGPoint, from view: UIView?) -> CGPoint {
        var converted = super.convert(point, from: view)
        if let telling, view === window {
            if point == telling.now { converted.x = telling.x } else if point == telling.before { converted.x = told }
        }
        return converted
    }

    private var restX: CGFloat = 0
    private var menuTimer: Task<Void, Error>?

    private func rest(at point: CGPoint) {
        restX = point.x
        menuTimer?.cancel()
        let tab = tab(at: point.x)
        guard bar.items[tab].hasMenu else { return }
        menuTimer = Task {
            try await Task.sleep(for: style.menuDelay)
            menu.show(tab)
        }
    }
}

private extension UIView {
    func descendant(named name: String) -> UIView? {
        if NSStringFromClass(type(of: self)).hasSuffix(name) { return self }
        return subviews.lazy.compactMap { $0.descendant(named: name) }.first
    }
}
