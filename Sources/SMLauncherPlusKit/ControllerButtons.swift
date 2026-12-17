import ControllerKit
import Foundation

/// The controller buttons the game knows, by config.ini's names.
public enum PadButton {
    private static let sources: [(name: String, sdl: String)] = [
        ("DpadUp", "dpup"), ("DpadDown", "dpdown"), ("DpadLeft", "dpleft"), ("DpadRight", "dpright"),
        ("A", "a"), ("B", "b"), ("X", "x"), ("Y", "y"), ("Lb", "leftshoulder"), ("Rb", "rightshoulder"),
        ("L2", "lefttrigger+"), ("R2", "righttrigger+"), ("L3", "leftstick"), ("R3", "rightstick"),
        ("Back", "back"), ("Start", "start"), ("Guide", "guide"),
    ]

    public static let all = sources.map(\.name)

    /// The list's name for a value in the file, with the game's aliases (L1 is Lb); nil for a combination.
    public static func match(_ value: String) -> String? {
        let alias = ["l1": "Lb", "r1": "Rb"][value.lowercased()]
        return alias ?? all.first { $0.caseInsensitiveCompare(value) == .orderedSame }
    }

    /// The button a value means; nil for a combination or nothing. The game is built with SDL3, whose names are places:
    /// A is the bottom button on every controller, a Switch's too.
    public static func button(_ value: String) -> ControllerButton? {
        guard let name = match(value), let source = sources.first(where: { $0.name == name }) else { return nil }
        return ControllerButton(sdlSource: source.sdl, byLabel: false)
    }

    public static func name(of button: ControllerButton) -> String? {
        let sdl = button.sdlSource(byLabel: false)
        return sources.first { $0.sdl == sdl }?.name
    }
}

extension SNESButton: Codable, CodingKeyRepresentable {}

extension ControlSettings {
    /// What player 1's controller does: the part of the settings each controller model has its own of.
    public struct Pad: Codable, Equatable, Sendable {
        public var buttons = ControlSettings.defaultButtons
        /// Fire missile, in recomp-ui's encoding (`PadBinding`); 0 leaves it unbound.
        public var missile = 0

        public init() {}

        /// Assigns a button by name, nil for none; a nil target is Fire missile. Whatever had it gets the old one, so
        /// one press never does two things. The others keep their spelling in the file.
        public mutating func assign(_ name: String?, to target: SNESButton?) {
            let missileKey = "missile"
            var all = Dictionary(uniqueKeysWithValues: buttons.map { ($0.key.rawValue, PadButton.match($0.value) ?? $0.value) })
            all[missileKey] = PadBinding.button(for: missile) ?? (missile == 0 ? "" : String(missile))
            let before = all
            all.trade(name ?? "", to: target?.rawValue ?? missileKey, unassigned: "")
            for button in SNESButton.allCases where all[button.rawValue] != before[button.rawValue] { buttons[button] = all[button.rawValue] }
            if all[missileKey] != before[missileKey] { missile = all[missileKey].flatMap { PadBinding.binding(forButton: $0) ?? Int($0) } ?? 0 }
        }

        /// A and B, and X and Y, trade places.
        public mutating func swapFaceButtons() {
            (buttons[.a], buttons[.b]) = (buttons[.b], buttons[.a])
            (buttons[.x], buttons[.y]) = (buttons[.y], buttons[.x])
        }
    }

    public var pad: Pad {
        get {
            var pad = Pad()
            pad.buttons = buttons
            pad.missile = missilePad
            return pad
        }
        set {
            buttons = newValue.buttons
            missilePad = newValue.missile
        }
    }

    // MARK: Each controller's buttons

    /// The launcher's own: each controller model's buttons. The game reads only config.ini.
    public static func controllersFile(game: URL) -> URL { game.appending(path: "controllers.json") }

    /// A profile without the file starts from its config.ini, so nobody's buttons change.
    public static func pads(game: URL) -> PerController<Pad> {
        .load(from: controllersFile(game: game)) ?? PerController(shared: read(game: game).pad)
    }

    /// Saves every controller's buttons, and gives the game those of `controller`, or of the last one used without one.
    public static func write(pads: PerController<Pad>, game: URL, controller: ConnectedController?) throws {
        var pads = pads
        pads.use(controller)
        try pads.save(to: controllersFile(game: game))
        var settings = read(game: game)
        settings.pad = pads.lastUsedValue
        try settings.write(game: game)
    }

    /// Before the game starts: config.ini gets the buttons of the controller in use. A profile whose buttons were
    /// never changed has no file, and is left as it is.
    public static func prepareLaunch(game: URL, controller: ConnectedController?) throws {
        guard let pads = PerController<Pad>.load(from: controllersFile(game: game)) else { return }
        try write(pads: pads, game: game, controller: controller)
    }
}
