import Darwin
import SwiftUI
import UIKit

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
        case .bootloader: return "Fastboot"
        case .powerOff: return "Power off"
        }
    }

    var question: LocalizedStringKey {
        switch self {
        case .restart: return "Restart?"
        case .bootloader: return "Restart into fastboot?"
        case .powerOff: return "Power off?"
        }
    }

    var symbol: String {
        switch self {
        case .restart: return "arrow.clockwise"
        case .bootloader: return "cable.connector"
        case .powerOff: return "power"
        }
    }

    var tint: Color {
        switch self {
        case .restart: return .blue
        case .bootloader: return .indigo
        case .powerOff: return .red
        }
    }
}

/// kern.hakios.reboot_to is there only with the kernel's REBOOT8998 driver.
enum Kernel {
    static var canRestartIntoFastboot: Bool {
        var size = 0
        return sysctlbyname("kern.hakios.reboot_to", nil, &size, nil, 0) == 0
    }
}

struct ContentView: View {
    @State private var asking: Destination?
    @State private var working = false
    @State private var failure: String?
    private let fastboot = Kernel.canRestartIntoFastboot

    var body: some View {
        VStack(spacing: 14) {
            ForEach(Destination.allCases) { destination in
                let available = destination != .bootloader || fastboot
                Button {
                    asking = destination
                } label: {
                    Row(destination: destination)
                }
                .buttonStyle(Press())
                .disabled(working || !available)
                .opacity(available ? 1 : 0.4)
            }
            if !fastboot {
                Text("Fastboot needs a newer HakiOS kernel")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .confirmationDialog(asking?.question ?? "", isPresented: isAsking, titleVisibility: .visible,
                            presenting: asking) { destination in
            Button(role: destination == .restart ? nil : .destructive) {
                go(destination)
            } label: {
                Text(destination.title)
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("It did not work", isPresented: isFailing) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure ?? "")
        }
        .overlay {
            if working {
                ZStack {
                    Color.black.opacity(0.3).ignoresSafeArea()
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                }
            }
        }
    }

    private var isAsking: Binding<Bool> {
        Binding(get: { asking != nil }, set: { if !$0 { asking = nil } })
    }

    private var isFailing: Binding<Bool> {
        Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
    }

    /// The helper, as root; it only comes back when it could not do it (otherwise the phone is going down).
    private func go(_ destination: Destination) {
        working = true
        let helper = Bundle.main.bundlePath + "/hakireboot-helper"
        DispatchQueue.global(qos: .userInitiated).async {
            var buffer = [CChar](repeating: 0, count: 1024)
            let status = haki_spawn_root(helper, destination.rawValue, &buffer, buffer.count)
            let said = String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async {
                guard status != 0 else { return }
                working = false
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

/// One button: its mark in its colour, and one word.
struct Row: View {
    let destination: Destination

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: destination.symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(destination.tint)
                .frame(width: 30)
            Text(destination.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// A press that answers the finger: a little smaller and lighter while held.
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
