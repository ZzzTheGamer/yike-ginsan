import SwiftUI
import AppKit

@MainActor
private final class CalendarLifecycle: NSObject, NSApplicationDelegate {
    var reopenCalendar: (() -> Void)?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let reopenCalendar else { return true }
        reopenCalendar()
        return false
    }
}

@main
struct MomentApp: App {
    @NSApplicationDelegateAdaptor(CalendarLifecycle.self) private var lifecycle
    @Environment(\.openWindow) private var openWindow
    @StateObject private var store = BlockStore()
    @StateObject private var plans = PlanStore()
    @StateObject private var wallet = RewardWallet()
    @StateObject private var pet = DesktopPet()

    var body: some Scene {
        Window("一刻 · 周日历", id: "mission-board") {
            BoardView(store: store, plans: plans, wallet: wallet, pet: pet)
                .environment(\.locale, chineseLocale)
                .preferredColorScheme(.light)
                .frame(minWidth: 760, minHeight: 450)
                .onAppear {
                    lifecycle.reopenCalendar = bringCalendarForward
                    pet.configure(openCalendar: bringCalendarForward)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1040, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("银桑") {
                Button("打开周日历", action: bringCalendarForward)
                Button(pet.isVisible ? "隐藏桌面银桑" : "显示桌面银桑") {
                    if pet.isVisible { pet.hide() } else { pet.show() }
                }
            }
        }
    }

    private func bringCalendarForward() {
        openWindow(id: "mission-board")
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            guard let calendar = NSApp.windows.first(where: {
                !($0 is NSPanel) && ($0.identifier?.rawValue == "mission-board" || $0.title == "一刻 · 周日历")
            }) else { return }
            if calendar.isMiniaturized { calendar.deminiaturize(nil) }
            calendar.makeKeyAndOrderFront(nil)
            calendar.attachedSheet?.makeKeyAndOrderFront(nil)
        }
    }
}
