//
//  FloatingDockView.swift
//  lara-f2 — Cyanide Home/SpringBoard port (AGPL-3.0, kolbicz/Cyanide)
//

import SwiftUI

struct FloatingDockView: View {
    @ObservedObject var mgr: laramgr
    @State private var running = false
    @State private var status = ""
    @State private var hasState = false
    @AppStorage("larpFloatingDockRecent") private var showRecent = true
    @AppStorage("larpFloatingDockLibrary") private var showLibrary = true

    var body: some View {
        List {
            Section(header: HeaderLabel(text: "iPad Dock (App Library)", icon: "dock.rectangle"),
                    footer: Text("Enables SpringBoard's iPad-style floating Dock with the App Library button on iPhone. In memory for the current SpringBoard session; Clean Up or a respring brings the stock Dock back. If Disable App Library is on, turn it off first.")) {
                CyanideHomeRunButton(title: "Enable iPad Dock", systemImage: "dock.rectangle",
                                     disabled: !mgr.rcready, running: running) {
                    apply()
                }
                CyanideHomeRunButton(title: "Relayout Dock", systemImage: "arrow.triangle.2.circlepath",
                                     disabled: !mgr.rcready, running: running) {
                    relayout()
                }
                Toggle("Recent apps", isOn: $showRecent)
                    .disabled(!mgr.rcready || running || !hasState)
                    .onChange(of: showRecent) { _ in updateOptions() }
                Toggle("App Library button", isOn: $showLibrary)
                    .disabled(!mgr.rcready || running || !hasState)
                    .onChange(of: showLibrary) { _ in updateOptions() }
                CyanideHomeRunButton(title: "Clean Up (Restore Stock Dock)", systemImage: "trash",
                                     disabled: !mgr.rcready, running: running) {
                    stop()
                }
                HStack {
                    Text(L("Dock State"))
                    Spacer()
                    Text(L(hasState ? "Active / Saved" : "Stock"))
                        .foregroundColor(.secondary)
                }
            }
            CyanideHomeStatusBanner(text: status)
        }
        .navigationTitle("iPad Dock")
        .onAppear {
            CyanideHomeRuntime.bootstrap()
            hasState = ch_floatingdock_has_state()
        }
    }

    private func apply() {
        running = true
        status = L("Creating the iPad Dock…")
        CyanideHomeRuntime.runSpringBoard(mgr, name: "iPad Dock") {
            ch_floatingdock_apply()
        } completion: { ok in
            running = false
            hasState = ch_floatingdock_has_state()
            if ok {
                TweakProfileStore.shared.update { $0.floatingDockEnabled = true }
                updateOptions()
            }
            status = ok ? L("iPad Dock enabled for this session.")
                        : L("Could not enable the iPad Dock. Check the log.")
        }
    }

    private func relayout() {
        running = true
        status = L("Relaying out iPad Dock…")
        CyanideHomeRuntime.runSpringBoard(mgr, name: "Relayout iPad Dock") {
            ch_floatingdock_relayout()
        } completion: { ok in
            running = false
            hasState = ch_floatingdock_has_state()
            status = ok ? L("Dock relaid out.") : L("Relayout did not complete.")
        }
    }

    private func stop() {
        running = true
        status = L("Restoring the stock Dock…")
        CyanideHomeRuntime.runSpringBoard(mgr, name: "Clean Up iPad Dock") {
            ch_floatingdock_stop()
        } completion: { ok in
            running = false
            hasState = ch_floatingdock_has_state()
            if ok {
                TweakProfileStore.shared.update { $0.floatingDockEnabled = false }
            }
            status = ok ? L("Stock Dock restored.") : L("Cleanup was partial; respring restores the stock Dock.")
        }
    }

    private func updateOptions() {
        guard mgr.rcready, hasState, !running else { return }
        running = true
        let recent = showRecent
        let library = showLibrary
        CyanideHomeRuntime.runSpringBoard(mgr, name: "iPad Dock Options") {
            ch_floatingdock_set_options(recent, library)
        } completion: { ok in
            running = false
            status = ok ? L("Dock options updated.") : L("Dock options unavailable on this build. Check the log.")
        }
    }
}
