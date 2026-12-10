import AppKit
import GameController
import LauncherKit
import SMLauncherPlusKit
import SwiftUI

/// Settings > Controls (S-012): the connected controller, and player 1's key and controller button for
/// each SNES button, written to the profile's keybinds.ini and config.ini. Locked while the game runs.
struct ControlsSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = ControlSettings()
    /// config.ini, read for the game's shortcuts that a key would also start.
    @State private var config = IniFile(text: "")
    @State private var loadedFor: UUID?
    @State private var saveError: String?
    @State private var controllers = ControllerMonitor()
    /// The row waiting for a key press or a click.
    @State private var listening: KeyTarget?
    @State private var monitor: Any?

    var body: some View {
        if let profile = model.currentProfile {
            form
                .task(id: LoadKey(profile: profile.uuid, playing: model.isPlaying)) { load(profile) }
                .onChange(of: settings) { old, new in
                    guard loadedFor == profile.uuid, old != new else { return }
                    save(profile)
                }
                .onChange(of: listening) { _, button in button == nil ? stopListening() : startListening() }
                .onDisappear { listening = nil }
        } else {
            Section {
                Text("Install the game to choose its controls.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var form: some View {
        Section {
            // Neutral controls: a column of accent-colored keys and buttons would shout.
            Grid(alignment: .leading, horizontalSpacing: Space.lg, verticalSpacing: Space.xs) {
                GridRow(alignment: .firstTextBaseline) {
                    Text("Button")
                    Text("Keyboard")
                    VStack(alignment: .leading) {
                        Text("Controller")
                        Text(connected)
                            .font(.caption)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(connected)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                ForEach(SNESButton.display) { button in
                    GridRow {
                        HStack(spacing: Space.xs) {
                            Text(button.title)
                            if let action = button.action {
                                Text(action).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        keyCell(.button(button))
                        Picker(button.title, selection: padBinding(button)) {
                            ForEach(PadButton.all, id: \.self) { name in
                                Text(PadButton.title(name)).tag(name)
                            }
                            if let value = settings.buttons[button], PadButton.match(value) == nil {
                                Text("Other (\(value))").tag(value)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                missileRow
            }
            .tint(.primary)
            HStack {
                Spacer()
                Button("Restore Defaults") { settings = ControlSettings() }
                    .disabled(settings == ControlSettings())
            }
        } header: {
            Text("Player 1")
        } footer: {
            footer
        }
        .disabled(model.isPlaying)
        if let saveError {
            Section {
                Label(saveError, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        if model.isPlaying {
            Text("Quit the game to change these settings.")
        } else {
            Text("Click a key, then press the new one or click a mouse button. The keyboard and a controller work at the same time. Changes apply the next time you play \(model.currentProfile?.name ?? "").")
        }
    }

    /// The Controller column's heading names what's connected now.
    private var connected: String {
        controllers.names.isEmpty ? String(localized: "None connected") : controllers.names.formatted(.list(type: .and))
    }

    // MARK: Keyboard

    // MARK: Fire missile

    /// 0.4.16's Fire missile: one missile per press, whatever weapon is selected. Unbound by default.
    private var missileRow: some View {
        GridRow {
            Text("Fire Missile")
            .help("Fires one missile without changing the selected weapon. It uses the device Player 1 plays with.")
            keyCell(.missile)
            Picker("Fire Missile", selection: missilePadBinding) {
                Text("Not set").tag(0)
                ForEach(PadButton.all, id: \.self) { name in
                    if let binding = PadBinding.binding(forButton: name) {
                        Text(PadButton.title(name)).tag(binding)
                    }
                }
                if settings.missilePad != 0, PadBinding.button(for: settings.missilePad) == nil {
                    Text("Other (\(settings.missilePad))").tag(settings.missilePad)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var missilePadBinding: Binding<Int> {
        Binding { settings.missilePad } set: { settings.missilePad = $0 }
    }

    /// The SDL name a row's key has, "None" when unbound.
    private func keyName(_ target: KeyTarget) -> String {
        switch target {
        case .button(let button): settings.keys[button] ?? "None"
        case .missile: settings.missileKey == 0 ? "None" : SDLKeyName.name(code: settings.missileKey) ?? String(localized: "Key \(settings.missileKey)")
        }
    }

    private func setKey(_ name: String, for target: KeyTarget) {
        switch target {
        case .button(let button): settings.keys[button] = name
        case .missile: settings.missileKey = SDLKeyName.code(of: name) ?? 0
        }
    }

    private func keyCell(_ target: KeyTarget) -> some View {
        let warning = conflict(target)
        let title = target.title
        return HStack(spacing: Space.xs) {
            Button {
                listening = listening == target ? nil : target
            } label: {
                Text(listening == target ? String(localized: "Press a key or click…") : KeyTitle.title(keyName(target)))
                    .foregroundStyle(listening == target ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.primary))
                    .frame(minWidth: 112)
            }
            .buttonStyle(.bordered)
            .contextMenu {
                Button("Clear Key") { setKey("None", for: target) }
                if case .button(let button) = target {
                    Button("Restore Default Key") { settings.keys[button] = ControlSettings.defaultKeys[button] }
                }
            }
            .accessibilityLabel(Text("Key for \(title)"))
            .accessibilityValue(Text(KeyTitle.title(keyName(target))))
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .opacity(warning == nil ? 0 : 1)
                .help(warning ?? "")
                .accessibilityHidden(warning == nil)
                .accessibilityLabel(Text(warning ?? ""))
        }
    }

    /// Why a key may surprise the player: another button, or one of the game's shortcuts, uses it too.
    private func conflict(_ target: KeyTarget) -> String? {
        var others: [String]
        switch target {
        case .button(let button):
            others = settings.buttons(sharingKeyOf: button).map(\.title)
            if settings.buttonsSharingMissileKey.contains(button) { others.append(KeyTarget.missile.title) }
        case .missile:
            others = settings.buttonsSharingMissileKey.map(\.title)
        }
        if !others.isEmpty {
            return String(localized: "Also used for \(others.formatted(.list(type: .and))).")
        }
        let hotkeys = ControlSettings.hotkeys(using: keyName(target), in: config)
        if !hotkeys.isEmpty {
            return String(localized: "Also starts a game shortcut: \(hotkeys.formatted(.list(type: .and))). Change it in config.ini.")
        }
        return nil
    }

    private func startListening() {
        stopListening()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
            guard let target = listening else { return event }
            // The game reads mouse buttons as keys too (Mouse1 is a left click).
            if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type) {
                if let name = SDLKeyName.name(macMouseButton: event.buttonNumber) {
                    setKey(name, for: target)
                    listening = nil
                }
                return nil
            }
            if event.type == .keyDown, event.keyCode == 53 {  // Escape cancels, as in any Mac field.
                listening = nil
                return nil
            }
            if event.type == .flagsChanged {
                // A modifier counts when it goes down, not when it's released.
                guard SDLKeyName.modifierKeyCodes.contains(event.keyCode), Self.isDown(event) else { return nil }
            }
            if let name = SDLKeyName.name(macKeyCode: event.keyCode) {
                setKey(name, for: target)
                listening = nil
            }
            return nil
        }
    }

    private func stopListening() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private static func isDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags
        switch event.keyCode {
        case 56, 60: return flags.contains(.shift)
        case 59, 62: return flags.contains(.control)
        case 58, 61: return flags.contains(.option)
        case 55, 54: return flags.contains(.command)
        case 57: return flags.contains(.capsLock)
        default: return false
        }
    }

    // MARK: Controller

    private func padBinding(_ button: SNESButton) -> Binding<String> {
        Binding {
            let value = settings.buttons[button] ?? ""
            return PadButton.match(value) ?? value
        } set: { name in
            // Picking the same button again keeps the spelling in the file (L1 stays L1).
            if PadButton.match(settings.buttons[button] ?? "") != name { settings.buttons[button] = name }
        }
    }

    // MARK: Files

    private func load(_ profile: Profile) {
        loadedFor = nil
        listening = nil
        settings = ControlSettings.read(game: profile.gameFolder)
        config = IniFile(text: (try? String(contentsOf: DisplaySettings.configFile(game: profile.gameFolder), encoding: .utf8)) ?? "")
        saveError = nil
        loadedFor = profile.uuid
    }

    private func save(_ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            try settings.write(game: profile.gameFolder)
            saveError = nil
        } catch {
            saveError = String(localized: "Unable to save the controls: \(error.localizedDescription)")
            model.log.post(.error, "Unable to save the controls: \(error.localizedDescription)", source: "Settings")
        }
    }
}

/// A row of the Keyboard column: an SNES button, or the game's Fire missile action.
enum KeyTarget: Hashable {
    case button(SNESButton)
    case missile

    var title: String {
        switch self {
        case .button(let button): button.title
        case .missile: String(localized: "Fire Missile")
        }
    }
}

extension SNESButton {
    var title: String {
        switch self {
        case .up: String(localized: "Up")
        case .down: String(localized: "Down")
        case .left: String(localized: "Left")
        case .right: String(localized: "Right")
        case .start: String(localized: "Start")
        case .select: String(localized: "Select")
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .l: "L"
        case .r: "R"
        }
    }

    /// What the button does in Super Metroid with its default controller setup.
    var action: String? {
        switch self {
        case .b: String(localized: "Jump")
        case .y: String(localized: "Shoot")
        case .a: String(localized: "Run")
        case .x: String(localized: "Cancel item")
        case .l: String(localized: "Aim down")
        case .r: String(localized: "Aim up")
        case .start: String(localized: "Pause")
        case .select: String(localized: "Switch item")
        default: nil
        }
    }
}

/// The controller buttons the game knows, named by where they sit so the names fit any controller.
enum PadButton {
    static let all = ["DpadUp", "DpadDown", "DpadLeft", "DpadRight", "A", "B", "X", "Y",
                      "Lb", "Rb", "L2", "R2", "L3", "R3", "Back", "Start", "Guide"]

    /// The list's name for a value in the file, with the game's aliases (L1 is Lb); nil for a combination.
    static func match(_ value: String) -> String? {
        let alias = ["l1": "Lb", "r1": "Rb"][value.lowercased()]
        return alias ?? all.first { $0.caseInsensitiveCompare(value) == .orderedSame }
    }

    static func title(_ name: String) -> String {
        switch name {
        case "DpadUp": String(localized: "D-pad Up")
        case "DpadDown": String(localized: "D-pad Down")
        case "DpadLeft": String(localized: "D-pad Left")
        case "DpadRight": String(localized: "D-pad Right")
        case "A": String(localized: "Bottom Button")
        case "B": String(localized: "Right Button")
        case "X": String(localized: "Left Button")
        case "Y": String(localized: "Top Button")
        case "Lb": String(localized: "Left Shoulder")
        case "Rb": String(localized: "Right Shoulder")
        case "L2": String(localized: "Left Trigger")
        case "R2": String(localized: "Right Trigger")
        case "L3": String(localized: "Left Stick Press")
        case "R3": String(localized: "Right Stick Press")
        case "Back": String(localized: "Back (View)")
        case "Start": String(localized: "Start (Menu)")
        case "Guide": String(localized: "Home")
        default: name
        }
    }
}

/// Mac names for SDL's key names.
enum KeyTitle {
    static func title(_ name: String) -> String {
        switch name.lowercased() {
        case "none", "": String(localized: "Not set")
        case "up": String(localized: "Up Arrow")
        case "down": String(localized: "Down Arrow")
        case "left": String(localized: "Left Arrow")
        case "right": String(localized: "Right Arrow")
        case "return", "enter": String(localized: "Return")
        case "space": String(localized: "Space")
        case "tab": String(localized: "Tab")
        case "escape": String(localized: "Escape")
        case "backspace": String(localized: "Delete")
        case "delete": String(localized: "Forward Delete")
        case "capslock": String(localized: "Caps Lock")
        case "left shift", "lshift": String(localized: "Left Shift")
        case "right shift", "rshift": String(localized: "Right Shift")
        case "left ctrl", "lctrl": String(localized: "Left Control")
        case "right ctrl", "rctrl": String(localized: "Right Control")
        case "left alt": String(localized: "Left Option")
        case "right alt": String(localized: "Right Option")
        case "left gui": String(localized: "Left Command")
        case "right gui": String(localized: "Right Command")
        case "mouse1": String(localized: "Left Click")
        case "mouse2": String(localized: "Middle Click")
        case "mouse3": String(localized: "Right Click")
        case "mouse4": String(localized: "Mouse Button 4")
        case "mouse5": String(localized: "Mouse Button 5")
        default: name.hasPrefix("Keypad") ? name.replacingOccurrences(of: "Keypad", with: String(localized: "Keypad")) : name
        }
    }
}

/// Names of the connected game controllers, kept current as they connect and disconnect.
/// Ported from AM2R Launcher Plus.
@MainActor @Observable
final class ControllerMonitor {
    private(set) var names: [String] = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        refresh()
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
    }

    private func refresh() {
        names = Self.connected()
    }

    static func connected() -> [String] {
        GCController.controllers().map { $0.vendorName ?? String(localized: "Controller") }
    }
}
