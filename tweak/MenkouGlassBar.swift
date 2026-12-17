import SwiftUI
import UIKit
import Combine

// MARK: - Model

final class MenkouGlassBarModel: ObservableObject {
    @Published var selectedIndex: Int = 0
    @Published var messageBadge: String = ""
}

private struct MenkouBarItem: Identifiable {
    let index: Int
    let title: String
    let icon: String
    let isSearch: Bool
    var id: Int { index }
}

private let menkouBarItems: [MenkouBarItem] = [
    MenkouBarItem(index: 0, title: "萤石", icon: "house.fill", isSearch: false),
    MenkouBarItem(index: 1, title: "消息", icon: "bell.fill", isSearch: false),
    MenkouBarItem(index: 2, title: "设置", icon: "gearshape.fill", isSearch: false),
    MenkouBarItem(index: 3, title: "搜索", icon: "magnifyingglass", isSearch: true)
]

private let menkouAccent = Color(red: 0.04, green: 0.48, blue: 1.0)

// MARK: - View

struct MenkouGlassBarView: View {
    @ObservedObject var model: MenkouGlassBarModel
    let onSelect: (Int) -> Void

    private var capsuleItems: [MenkouBarItem] {
        menkouBarItems.filter { !$0.isSearch }
    }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    ForEach(capsuleItems) { item in
                        Button {
                            onSelect(item.index)
                        } label: {
                            itemLabel(item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .glassEffect(.regular.interactive(), in: Capsule())

                Button {
                    onSelect(3)
                } label: {
                    searchLabel()
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Circle())
            }
            .frame(height: 58)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    @ViewBuilder
    private func itemLabel(_ item: MenkouBarItem) -> some View {
        let selected = model.selectedIndex == item.index
        ZStack {
            if selected {
                Capsule()
                    .fill(Color.primary.opacity(0.11))
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.7)
                    )
            }
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: item.icon)
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: 30, height: 23)
                    if item.index == 1 && !model.messageBadge.isEmpty {
                        Text(model.messageBadge)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Capsule().fill(Color.red))
                            .offset(x: 12, y: -8)
                    }
                }
                Text(item.title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? menkouAccent : Color.primary.opacity(0.80))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func searchLabel() -> some View {
        let selected = model.selectedIndex == 3
        ZStack {
            if selected {
                Circle()
                    .fill(Color.primary.opacity(0.11))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.7)
                    )
                    .padding(4)
            }
            Image(systemName: "magnifyingglass")
                .font(.system(size: 21, weight: .semibold))
        }
        .foregroundStyle(selected ? menkouAccent : Color.primary.opacity(0.80))
        .frame(width: 58, height: 58)
        .contentShape(Circle())
    }
}

// MARK: - Host

private final class MenkouGlassBarHost: UIViewController {
    // Uses UIViewController's own inherited `tabBarController` property:
    // this controller is added as a child of the UITabBarController.
    let model = MenkouGlassBarModel()
    private var hosting: UIHostingController<MenkouGlassBarView>?
    private var timer: Timer?

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    convenience init() {
        self.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = true

        let rootView = MenkouGlassBarView(model: model) { [weak self] index in
            MenkouSelectTab(index)
            DispatchQueue.main.async {
                if let tbc = self?.tabBarController {
                    let selected = Int(tbc.selectedIndex)
                    if self?.model.selectedIndex != selected {
                        self?.model.selectedIndex = selected
                    }
                }
            }
        }

        let hc = UIHostingController(rootView: rootView)
        hc.view.backgroundColor = .clear
        hc.view.isOpaque = false
        addChild(hc)
        view.addSubview(hc.view)
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hc.view.topAnchor.constraint(equalTo: view.topAnchor),
            hc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hc.didMove(toParent: self)
        hosting = hc

        let t = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func tick() {
        guard let tbc = tabBarController, let rootView = tbc.view else { return }
        let width = rootView.bounds.width
        let height = rootView.bounds.height
        if width <= 1 || height <= 1 { return }

        if tbc.tabBar.alpha != 0 {
            tbc.tabBar.alpha = 0
        }
        if tbc.tabBar.isUserInteractionEnabled {
            tbc.tabBar.isUserInteractionEnabled = false
        }

        let barFrame = tbc.tabBar.convert(tbc.tabBar.bounds, to: rootView)
        let homeInset = max(0, barFrame.height - 49)
        let bottom: CGFloat
        if barFrame.height >= 60 {
            bottom = height - homeInset + 4
        } else {
            bottom = height - 8
        }
        let hostHeight: CGFloat = 66
        let target = CGRect(x: 12, y: bottom - hostHeight, width: width - 24, height: hostHeight)
        if view.frame != target {
            view.frame = target
        }

        let selectedNav = tbc.selectedViewController as? UINavigationController
        let pushedHidesBar = selectedNav?.topViewController?.hidesBottomBarWhenPushed ?? false
        let nativeBarOffscreen = barFrame.minY >= height - 1 || barFrame.maxY <= 0
        let hidden = tbc.tabBar.isHidden || nativeBarOffscreen || pushedHidesBar || tbc.presentedViewController != nil
        if view.isHidden != hidden {
            view.isHidden = hidden
        }
        if hosting?.view.isHidden != hidden {
            hosting?.view.isHidden = hidden
        }

        if !hidden, rootView.subviews.last !== view {
            rootView.bringSubviewToFront(view)
        }

        let selected = Int(tbc.selectedIndex)
        if model.selectedIndex != selected {
            model.selectedIndex = selected
        }
        let badge = MenkouCurrentMessageBadgeText() ?? ""
        if model.messageBadge != badge {
            model.messageBadge = badge
        }
    }
}

// MARK: - Registry / C entry

private final class MenkouGlassBarRegistry {
    static var host: MenkouGlassBarHost?
}

@_cdecl("MenkouInstallGlassBar")
public func menkouInstallGlassBarEntry(_ tabBarPointer: UnsafeMutableRawPointer) {
    let tbc = Unmanaged<UITabBarController>.fromOpaque(tabBarPointer).takeUnretainedValue()
    DispatchQueue.main.async {
        if let existing = MenkouGlassBarRegistry.host, existing.tabBarController === tbc {
            return
        }
        if let existing = MenkouGlassBarRegistry.host {
            existing.willMove(toParent: nil)
            existing.view.removeFromSuperview()
            existing.removeFromParent()
        }
        let host = MenkouGlassBarHost()
        tbc.addChild(host)
        tbc.view.addSubview(host.view)
        host.didMove(toParent: tbc)
        MenkouGlassBarRegistry.host = host
    }
}