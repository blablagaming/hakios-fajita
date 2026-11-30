import Darwin
import SwiftUI

@main
struct HakiRebootApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

/// Where the phone goes; the raw value is the helper's argument (Helper/main.c).
enum Destination: String, CaseIterable, Identifiable {
    case restart = "reboot"
    case bootloader = "bootloader"
    case powerOff = "halt"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .restart: return "Restart"
        case .bootloader: return "Fastboot (bootloader)"
        case .powerOff: return "Power off"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .restart: return "Into iOS again"
        case .bootloader: return "The phone's own boot loader, for fastboot from a computer"
        case .powerOff: return "Hold the power key to start it again"
        }
    }

    var symbol: String {
        switch self {
        case .restart: return "arrow.clockwise"
        case .bootloader: return "cable.connector"
        case .powerOff: return "power"
        }
    }

    var question: LocalizedStringKey {
        switch self {
        case .restart: return "Restart the phone?"
        case .bootloader: return "Restart into fastboot?"
        case .powerOff: return "Power off the phone?"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .restart: return "Apps are closed and iOS starts again."
        case .bootloader: return "The phone stops in the boot loader's fastboot screen. To come back to iOS: press the power key (START), or run fastboot reboot on a computer."
        case .powerOff: return "Apps are closed and the phone turns off."
        }
    }

    var action: LocalizedStringKey {
        switch self {
        case .restart: return "Restart"
        case .bootloader: return "Restart into fastboot"
        case .powerOff: return "Power off"
        }
    }

    var progress: LocalizedStringKey {
        switch self {
        case .restart: return "Restarting…"
        case .bootloader: return "Restarting into fastboot…"
        case .powerOff: return "Powering off…"
        }
    }
}

/// What this kernel can do: kern.hakios.reboot_to is there only with the REBOOT8998 driver.
enum Kernel {
    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size + 1)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    static var canRestartIntoFastboot: Bool { string("kern.hakios.reboot_to") != nil }
}

struct ContentView: View {
    @State private var asking: Destination?
    @State private var working: Destination?
    @State private var failure: String?
    private let fastboot = Kernel.canRestartIntoFastboot

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Destination.allCases) { destination in
                        Button {
                            asking = destination
                        } label: {
                            row(destination)
                        }
                        .disabled(working != nil || (destination == .bootloader && !fastboot))
                    }
                } footer: {
                    if !fastboot {
                        Text("This HakiOS kernel cannot restart into fastboot yet (it has no kern.hakios.reboot_to). Restart and power off still work.")
                    }
                }
                Section {
                    Text("Recovery is not offered: HakiOS's slot has no recovery of its own, and Android's is in the other slot.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Reboot to")
            .confirmationDialog(asking?.question ?? "", isPresented: isAsking, titleVisibility: .visible,
                                presenting: asking) { destination in
                Button(role: destination == .restart ? nil : .destructive) {
                    go(destination)
                } label: {
                    Text(destination.action)
                }
                Button("Cancel", role: .cancel) {}
            } message: { destination in
                Text(destination.explanation)
            }
            .alert("It did not work", isPresented: isFailing) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(verbatim: failure ?? "")
            }
            .overlay {
                if let working {
                    VStack(spacing: 14) {
                        ProgressView()
                            .controlSize(.large)
                        Text(working.progress)
                            .font(.headline)
                    }
                    .padding(28)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
    }

    private func row(_ destination: Destination) -> some View {
        HStack(spacing: 14) {
            Image(systemName: destination.symbol)
                .font(.title2)
                .frame(width: 32)
                .foregroundStyle(destination == .powerOff ? Color.red : Color.accentColor)
            VStack(alignment: .leading, spacing: 3) {
                Text(destination.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(destination.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private var isAsking: Binding<Bool> {
        Binding(get: { asking != nil }, set: { if !$0 { asking = nil } })
    }

    private var isFailing: Binding<Bool> {
        Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
    }

    /// The helper, as root; it only comes back when it could not do it (otherwise the phone is going down).
    private func go(_ destination: Destination) {
        working = destination
        let helper = Bundle.main.bundlePath + "/hakireboot-helper"
        DispatchQueue.global(qos: .userInitiated).async {
            var buffer = [CChar](repeating: 0, count: 1024)
            let status = haki_spawn_root(helper, destination.rawValue, &buffer, buffer.count)
            let said = String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async {
                guard status != 0 else { return }
                working = nil
                if status < 0 {
                    let format = NSLocalizedString("The helper could not be started: %@", comment: "")
                    failure = String(format: format, String(cString: strerror(-status)))
                } else if said.isEmpty {
                    failure = String(format: NSLocalizedString("The helper ended with status %d.", comment: ""), status)
                } else {
                    failure = said
                }
            }
        }
    }
}
