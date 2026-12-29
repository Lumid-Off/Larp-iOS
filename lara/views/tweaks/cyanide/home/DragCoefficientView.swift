//
//  DragCoefficientView.swift
//  lara-f2 — Cyanide Home/SpringBoard port (AGPL-3.0, kolbicz/Cyanide)
//

import SwiftUI

struct DragCoefficientView: View {
    @ObservedObject var mgr: laramgr
    @AppStorage("ch_drag_coefficient") private var coefficient: Double = 1.0
    @State private var running = false
    @State private var status = ""

    var body: some View {
        List {
            Section(header: HeaderLabel(text: "Animation Speed", icon: "speedometer"),
                    footer: Text("Adjusts SpringBoard animation duration. 100% is the standard duration; 50% is twice as fast and 200% is twice as slow. Some animations may ignore this setting. Restore Stock returns to 100%.")) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("Drag Coefficient"))
                        Spacer()
                        Text("\(Int((coefficient * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                    Slider(value: $coefficient, in: 0.01...2.0, step: 0.01)
                }
            }

            Section(header: HeaderLabel(text: "Actions", icon: "wrench.and.screwdriver")) {
                CyanideHomeRunButton(title: "Apply Drag Coefficient", systemImage: "checkmark.circle",
                                     disabled: !mgr.rcready, running: running) {
                    apply()
                }
                CyanideHomeRunButton(title: "Restore Stock (1.00)", systemImage: "arrow.uturn.backward",
                                     disabled: !mgr.rcready, running: running) {
                    coefficient = 1.0
                    apply()
                }

            }
            CyanideHomeStatusBanner(text: status)
        }
        .navigationTitle("Drag Coefficient")
        .onAppear { CyanideHomeRuntime.bootstrap() }
    }

    private func apply() {
        running = true
        let value = coefficient.isFinite ? min(2.0, max(0.01, coefficient)) : 1.0
        coefficient = value
        status = L("Applying drag coefficient…")
        CyanideHomeRuntime.runSpringBoard(mgr, name: String(format: "Drag Coefficient %.2f", value)) {
            ch_drag_coefficient_apply(value)
        } completion: { ok in
            running = false
            if ok {
                TweakProfileStore.shared.update { $0.dragCoefficientEnabled = abs(value - 1.0) > 0.001 }
            }
            status = ok ? L("Drag coefficient applied for this session.")
                        : L("Apply failed or could not verify the coefficient. Check the log.")
        }
    }

}
