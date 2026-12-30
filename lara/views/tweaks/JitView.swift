//
//  JitView.swift
//  lara
//
//  Created by ruter on 06.04.26.
//

import SwiftUI

struct proc: Identifiable {
    let id = UUID()
    let name: String
    let bundle: String
    let executable: String
    let path: String
    let icon: UIImage?
}

struct JitView: View {
    @ObservedObject private var mgr = laramgr.shared
    @State private var query = ""
    @State private var allprocs: [proc] = []
    @State private var enablingbid: String? = nil
    @State private var onlyDebuggable = false

    private var filteredprocs: [proc] {
        let base = onlyDebuggable
            ? allprocs.filter { CyanideAppScanner.profileAllowsDebugging(appPath: $0.path) }
            : allprocs
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return base }

        let q = trimmed.lowercased()
        return base.filter { process in
            process.name.lowercased().contains(q) || process.bundle.lowercased().contains(q)
        }
    }
    
    var body: some View {
        List {
            if !mgr.sbxready {
                Section {
                    Text("Sandbox escape not ready. Run the sandbox escape first.")
                        .foregroundColor(.secondary)
                } header: {
                    Text("Status")
                }
            }

            Section {
                HStack {
                    TextField("Search", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button {
                        loadprocs()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(Text(L("Refresh")))
                    .disabled(!mgr.sbxready)
                }

                Toggle(L("get-task-allow apps only"), isOn: $onlyDebuggable)
            }

            Section {
                if filteredprocs.isEmpty {
                    Text(L(query.isEmpty ? "No apps found." : "No matches."))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(filteredprocs) { proc in
                        HStack {
                            if let icon = proc.icon {
                                Image(uiImage: icon)
                                    .resizable()
                                    .frame(width: 40, height: 40)
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                            } else {
                                Image(systemName: "app.dashed")
                                    .font(.title3)
                                    .foregroundColor(.secondary)
                                    .frame(width: 40, height: 40)
                                    .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 9))
                            }

                            VStack(alignment: .leading) {
                                Text(proc.name)
                                    .font(.headline)
                                Text(proc.bundle)
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }

                            Spacer()

                            Button {
                                enablejit(bundleID: proc.bundle)
                            } label: {
                                if enablingbid == proc.bundle {
                                    ProgressView()
                                } else {
                                    Text("Enable")
                                }
                            }
                            .disabled(enablingbid != nil || !mgr.dsready)
                        }
                    }
                }
            } footer: {
                Text("Only works on apps with the `get-task-allow` entitlement.")
            }
        }
        .navigationTitle("JIT Enabler")
        .onAppear {
            if mgr.sbxready {
                loadprocs()
            } else {
                allprocs.removeAll()
            }
        }
        .onChange(of: mgr.sbxready) { ready in
            if ready {
                loadprocs()
            } else {
                allprocs.removeAll()
            }
        }
    }

    func loadprocs() {
        guard mgr.sbxready else {
            DispatchQueue.main.async {
                allprocs.removeAll()
            }
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            var apps: [proc] = []
            let paths = ["/Applications", "/var/containers/Bundle/Application"]

            for path in paths {
                guard let items = try? FileManager.default.contentsOfDirectory(atPath: path) else { continue }

                for item in items {
                    let itempath = path + "/" + item
                    var isdir: ObjCBool = false
                    if FileManager.default.fileExists(atPath: itempath, isDirectory: &isdir), isdir.boolValue {
                        if path == "/var/containers/Bundle/Application" {
                            guard let uuiditems = try? FileManager.default.contentsOfDirectory(atPath: itempath) else { continue }

                            for uuidItem in uuiditems {
                                let appbundlepath = itempath + "/" + uuidItem
                                if appbundlepath.hasSuffix(".app") {
                                    addapp(atPath: appbundlepath, to: &apps)
                                }
                            }
                        } else {
                            if itempath.hasSuffix(".app") {
                                addapp(atPath: itempath, to: &apps)
                            }
                        }
                    }
                }
            }

            apps.sort { $0.name.lowercased() < $1.name.lowercased() }

            DispatchQueue.main.async {
                allprocs = apps
            }
        }
    }

    private func enablejit(bundleID: String) {
        guard enablingbid == nil else { return }
        guard mgr.dsready else {
	            globallogger.log("kernel r/w not ready")
	            return
	        }

	        enablingbid = bundleID
	        globallogger.log("(jit) enabling for \(bundleID)...")

	        let runenable: () -> Void = {
				guard let sbProc = mgr.sbProc else {
					globallogger.log("(jit) error: sbProc is nil")
					DispatchQueue.main.async { enablingbid = nil }
					return
				}

				DispatchQueue.global(qos: .userInitiated).async {
					// enable_jit now takes the executable name and the app
					// container path (ported from Eld3rly/lara-f2): the JIT
					// attach needs the container to resolve the target's
					// signed pages.
					guard let app = allprocs.first(where: { $0.bundle == bundleID }) else {
						globallogger.log("(jit) error: no app entry for \(bundleID)")
						DispatchQueue.main.async { enablingbid = nil }
						return
					}
					let err: Int32 = app.executable.withCString { (cStr: UnsafePointer<Int8>) -> Int32 in
						return enable_jit(sbProc, cStr, app.path)
					}

					DispatchQueue.main.async {
						if err == 0 {
							globallogger.log("(jit) enabled for \(bundleID)")
						} else {
							globallogger.log("(jit) error enabling for \(bundleID)!")
						}
						enablingbid = nil
					}
				}
			}

	        if mgr.rcrunning {
	            runenable()
	        } else {
	            mgr.rcinit(process: "SpringBoard", migbypass: false) { success in
	                if success {
	                    runenable()
	                } else {
	                    globallogger.log("(jit) rcinit failed")
	                    enablingbid = nil
	                }
	            }
        }
    }
        
    func addapp(atPath apppath: String, to apps: inout [proc]) {
        let infopath = apppath + "/Info.plist"
        var name = (apppath as NSString).lastPathComponent
        var bundle = "unknown"
        var executable = (name as NSString).deletingPathExtension
        var icon: UIImage? = nil
        
        if let info = NSDictionary(contentsOfFile: infopath) {
            
            if let displayname = info["CFBundleDisplayName"] as? String {
                name = displayname
            } else if let bundlename = info["CFBundleName"] as? String {
                name = bundlename
            }
            
            if let bid = info["CFBundleIdentifier"] as? String {
                bundle = bid
            }

            if let exec = info["CFBundleExecutable"] as? String {
                executable = exec
            }
            
            if let icons = info["CFBundleIcons"] as? [String: Any],
               let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
               let iconfiles = primary["CFBundleIconFiles"] as? [String],
               let iconname = iconfiles.last {
                
                let iconpath = apppath + "/" + iconname
                
                if let image = UIImage(contentsOfFile: iconpath) {
                    icon = image
                } else if let image = UIImage(contentsOfFile: iconpath + "@2x.png") {
                    icon = image
                } else if let image = UIImage(contentsOfFile: iconpath + ".png") {
                    icon = image
                }
            }
        }
        
        let finalicon = icon ?? UIImage(named: "unknown")
        apps.append(proc(name: name, bundle: bundle, executable: executable, path: apppath, icon: finalicon))
    }
}
