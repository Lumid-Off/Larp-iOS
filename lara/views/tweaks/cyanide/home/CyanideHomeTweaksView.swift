//
//  CyanideHomeTweaksView.swift
//  lara-f2 — Cyanide Home/SpringBoard port hub
//
//  Ported from Cyanide (AGPL-3.0, github.com/kolbicz/Cyanide).
//

import SwiftUI

struct CyanideHomeTweaksView: View {
    @ObservedObject var mgr: laramgr

    var body: some View {
        List {
            Section(header: HeaderLabel(text: "Home Screen", icon: "house")) {
                row("rectangle.expand.vertical", .blue, "Home Layout Extras", "Padding and per-icon scaling",
                    locked: !mgr.rcready, lockReason: "Needs RC") { HomeLayoutExtrasView(mgr: mgr) }
                row("iphone", .teal, "Hide Home Bar", "Zeroes MaterialKit Assets.car with backup",
                    locked: !mgr.vfsready, lockReason: "Needs VFS") { HideHomeBarView(mgr: mgr) }
                row("rectangle.3.group", .indigo, "SBCustomizer Extras", "Page capacities, dock placement, labels",
                    locked: !mgr.rcready, lockReason: "Needs RC") { SBCustomizerExtrasView(mgr: mgr) }
            }

            Section(header: HeaderLabel(text: "SpringBoard", icon: "square.grid.3x3")) {
                row("bell.badge.fill", .orange, "Axon Lite", "Grouped notification badges",
                    locked: !mgr.rcready, lockReason: "Needs RC") { AxonLiteView(mgr: mgr) }
                row("square.grid.2x2.fill", .purple, "App Switcher Grid", "Grid app switcher with restore",
                    locked: !mgr.rcready, lockReason: "Needs RC") { AppSwitcherGridView(mgr: mgr) }
                row("rectangle.stack.badge.minus", .red, "Switcher Auto-Close", "Remove cards when apps quit",
                    locked: !mgr.rcready, lockReason: "Needs RC") { SwitcherAutoCloseView(mgr: mgr) }
                row("car.fill", .green, "CarPlay without Siri", "Launch CarPlay without Siri",
                    locked: !mgr.dsready, lockReason: "Needs Exploit") { CarPlayWithoutSiriView(mgr: mgr) }
            }

            Section(header: HeaderLabel(text: "Lock Screen", icon: "lock")) {
                row("timer", .cyan, "Lock Screen Duration", "Extend idle dim-to-sleep floor",
                    locked: !mgr.rcready && !mgr.vfsready && !mgr.sbxready, lockReason: "Needs System") { LockScreenDurationView(mgr: mgr) }
                row("hand.tap.fill", .blue, "Double-Tap to Lock", "Double-tap empty areas to lock",
                    locked: !mgr.rcready, lockReason: "Needs RC") { DoubleTapToLockView(mgr: mgr) }
            }

            Section(header: HeaderLabel(text: "SpringBoard Animation & App Library", icon: "sparkles")) {
                row("eye.slash.fill", .gray, "Disable App Library", "Hide the trailing App Library page",
                    locked: !mgr.rcready, lockReason: "Needs RC") { DisableAppLibraryView(mgr: mgr) }
                row("arrow.down.right.and.arrow.up.left", .mint, "Disable Icon Fly-In", "Skip unlock icon fly-in animation",
                    locked: !mgr.rcready, lockReason: "Needs RC") { DisableIconFlyInView(mgr: mgr) }
                row("app.badge", .blue, "Hide New App Dots", "Clear blue new/updated dots",
                    locked: !mgr.rcready, lockReason: "Needs RC") { HideNewAppDotsView(mgr: mgr) }
                row("bolt.slash.fill", .yellow, "Zero Wake Animation", "Instant screen wake",
                    locked: !mgr.rcready, lockReason: "Needs RC") { ZeroWakeAnimationView(mgr: mgr) }
                row("sun.min.fill", .orange, "Zero Backlight Fade", "Skip wake backlight fade",
                    locked: !mgr.rcready, lockReason: "Needs RC") { ZeroBacklightFadeView(mgr: mgr) }
            }
        }
        .navigationTitle("Cyanide Home Tweaks")
        .onAppear { CyanideHomeRuntime.bootstrap() }
    }

    @ViewBuilder
    private func row<Destination: View>(_ icon: String, _ color: Color,
                                        _ title: String, _ subtitle: String,
                                        locked: Bool,
                                        lockReason: String = "Needs setup",
                                        @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            TweakRowLabel(icon: icon, color: color, title: title, subtitle: subtitle, locked: locked, lockReason: lockReason)
        }
        .disabled(locked)
    }
}

#Preview {
    CyanideHomeTweaksView(mgr: laramgr.shared)
}
