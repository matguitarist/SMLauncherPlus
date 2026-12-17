import AppKit
import ControllerKit
import ControllerKitUI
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
    @State private var pads = PerController(shared: ControlSettings.Pad())
    /// The row waiting for a key press or a click.
    @State private var listening: KeyTarget?
    /// The row waiting for a press on a controller.
    @State private var padListening: KeyTarget?
    @State private var monitor: Any?

    private var controllers: ControllerMonitor { model.controllers }
    /// The buttons of the controller in use: each model keeps its own.
    private var pad: ControlSettings.Pad {
        get { pads[controllers.current] }
        nonmutating set { pads[controllers.current] = newValue }
    }

    var body: some View {
        if let profile = model.currentProfile {
            form
                .task(id: LoadKey(profile: profile.uuid, playing: model.isPlaying)) { load(profile) }
                .onChange(of: settings) { old, new in
                    guard loadedFor == profile.uuid, old != new else { return }
                    save(profile)
                }
                .onChange(of: pads) { old, new in
                    guard loadedFor == profile.uuid, old != new else { return }
                    save(profile)
                }
                .onChange(of: listening) { _, target in
                    if target != nil { padListening = nil }
                    updateListening()
                }
                .onChange(of: padListening) { _, target in
                    if target != nil { listening = nil }
                    updateListening()
                }
                .onAppear { controllers.startWatchingPresses() }
                .onDisappear {
                    listening = nil
                    padListening = nil
                    controllers.stopWatchingPresses()
                }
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
                                .foregroundStyle(isPressed(.button(button)) ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.primary))
                            if let action = button.action {
                                Text(action).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        keyCell(.button(button))
                        padCell(.button(button))
                    }
                }
                missileRow
            }
            .tint(.primary)
            HStack {
                Button("Swap A/B and X/Y") { pad.swapFaceButtons() }
                    .help("Trades the controller's buttons for A and B, and for X and Y. On a Super Nintendo controller, A is on the right and X on top.")
                Spacer()
                Button("Restore Defaults") { settings = ControlSettings(); pad = ControlSettings.Pad() }
                    .disabled(settings.keys == ControlSettings.defaultKeys && settings.missileKey == 0 && pad == ControlSettings.Pad())
            }
        } header: {
            Text("Player 1")
        } footer: {
            footer
        }
        .disabled(model.isPlaying)
        Section {
            ConnectedControllersList(controllers, accent: Palette.accent)
            ControllerIconsPicker(selection: Bindable(controllers).chosenIcons)
        } header: {
            Text("Controllers")
        } footer: {
            Text("Each kind of controller keeps its own buttons. The game uses those of the one you used last when it starts.")
        }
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
            Text("Click a key or a controller button, then press the new one. A key can also be a mouse click. The keyboard and a controller work at the same time. Changes apply the next time you play \(model.currentProfile?.name ?? "").")
        }
    }

    /// The Controller column's heading names what's connected now.
    private var connected: String {
        guard let current = controllers.current else { return String(localized: "None connected") }
        return current.name ?? String(localized: "Controller")
    }

    // MARK: Keyboard

    // MARK: Fire missile

    /// 0.4.16's Fire missile: one missile per press, whatever weapon is selected. Unbound by default.
    private var missileRow: some View {
        GridRow {
            Text("Fire Missile")
                .foregroundStyle(isPressed(.missile) ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.primary))
                .help("Fires one missile without changing the selected weapon. It uses the device Player 1 plays with.")
            keyCell(.missile)
            padCell(.missile)
        }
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

    private func updateListening() {
        stopListening()
        guard listening != nil || padListening != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
            if padListening != nil {
                guard event.type == .keyDown, event.keyCode == 53 else { return event }
                padListening = nil
                return nil
            }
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

    /// What a row's button has in config.ini, "" for nothing.
    private func padValue(_ target: KeyTarget) -> String {
        switch target {
        case .button(let button): pad.buttons[button] ?? ""
        case .missile: PadBinding.button(for: pad.missile) ?? (pad.missile == 0 ? "" : String(pad.missile))
        }
    }

    private func padCell(_ target: KeyTarget) -> some View {
        let value = padValue(target)
        return ControllerButtonPicker(String(localized: "Controller button for \(target.title)"),
                                      selection: Binding { PadButton.button(value) } set: { assign($0, to: target) },
                                      isListening: Binding { padListening == target } set: { padListening = $0 ? target : nil },
                                      monitor: controllers, choices: PadButton.all.compactMap(PadButton.button),
                                      unknown: value.isEmpty ? nil : String(localized: "Other (\(value))"))
            .pressedHighlight(isPressed(target), accent: Palette.accent, cornerRadius: Radius.control)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func assign(_ button: ControllerButton?, to target: KeyTarget) {
        let name = button.flatMap(PadButton.name)
        switch target {
        case .button(let snes): pad.assign(name, to: snes)
        case .missile: pad.assign(name, to: nil)
        }
    }

    /// Whether what plays this row on the controller is held down now. The left stick moves like the d-pad.
    private func isPressed(_ target: KeyTarget) -> Bool {
        if case .button(let button) = target, let direction = button.direction, controllers.leftStick.contains(direction) { return true }
        return PadButton.button(padValue(target)).map(controllers.pressed.contains) ?? false
    }

    // MARK: Files

    private func load(_ profile: Profile) {
        loadedFor = nil
        listening = nil
        padListening = nil
        settings = ControlSettings.read(game: profile.gameFolder)
        pads = ControlSettings.pads(game: profile.gameFolder)
        config = IniFile(text: (try? String(contentsOf: DisplaySettings.configFile(game: profile.gameFolder), encoding: .utf8)) ?? "")
        saveError = nil
        loadedFor = profile.uuid
    }

    private func save(_ profile: Profile) {
        guard !model.isPlaying else { return }
        do {
            // Only a real change: showing the page must not make the file.
            if pads != ControlSettings.pads(game: profile.gameFolder) {
                try ControlSettings.write(pads: pads, game: profile.gameFolder, controller: controllers.current)
            }
            // The controller's buttons stay as the line above left them.
            var keys = settings
            keys.pad = ControlSettings.read(game: profile.gameFolder).pad
            try keys.write(game: profile.gameFolder)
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

    /// The d-pad direction this is, if it's one.
    var direction: ControllerButton? {
        switch self {
        case .up: .dpadUp
        case .down: .dpadDown
        case .left: .dpadLeft
        case .right: .dpadRight
        default: nil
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
