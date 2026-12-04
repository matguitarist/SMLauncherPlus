import Foundation

/// SDL's names for keys (SDL_GetScancodeName), which keybinds.ini uses. SDL names a key by where it
/// sits on a US keyboard, as macOS's virtual key codes do, so a key code maps to one name on any layout.
public enum SDLKeyName {
    /// The SDL name for a Mac virtual key code (NSEvent.keyCode), or nil for a key SDL can't name.
    public static func name(macKeyCode code: UInt16) -> String? { table[code] }

    private static let table: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B",
        12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 31: "O", 32: "U", 34: "I", 35: "P",
        37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        24: "=", 27: "-", 30: "]", 33: "[", 39: "'", 41: ";", 42: "\\", 43: ",", 44: "/", 47: ".", 50: "`",
        36: "Return", 48: "Tab", 49: "Space", 51: "Backspace", 53: "Escape", 57: "CapsLock",
        56: "Left Shift", 60: "Right Shift", 59: "Left Ctrl", 62: "Right Ctrl",
        58: "Left Alt", 61: "Right Alt", 55: "Left GUI", 54: "Right GUI",
        123: "Left", 124: "Right", 125: "Down", 126: "Up",
        114: "Insert", 115: "Home", 116: "PageUp", 117: "Delete", 119: "End", 121: "PageDown",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        82: "Keypad 0", 83: "Keypad 1", 84: "Keypad 2", 85: "Keypad 3", 86: "Keypad 4", 87: "Keypad 5",
        88: "Keypad 6", 89: "Keypad 7", 91: "Keypad 8", 92: "Keypad 9", 65: "Keypad .", 67: "Keypad *",
        69: "Keypad +", 75: "Keypad /", 76: "Keypad Enter", 78: "Keypad -", 81: "Keypad =", 71: "Numlock",
    ]

    /// keybinds.ini's names for mouse buttons, by SDL button number - 1: left, middle, right, back, forward.
    public static let mouseNames = ["Mouse1", "Mouse2", "Mouse3", "Mouse4", "Mouse5"]

    /// The name for a Mac mouse button (NSEvent.buttonNumber: 0 left, 1 right, 2 middle, 3 and 4 the side buttons).
    public static func name(macMouseButton button: Int) -> String? {
        switch button {
        case 0: "Mouse1"
        case 1: "Mouse3"
        case 2: "Mouse2"
        case 3: "Mouse4"
        case 4: "Mouse5"
        default: nil
        }
    }

    /// The number config.ini's [Controller] action keys hold: the SDL scancode, or 512 + the SDL
    /// button for a mouse button (513 is Mouse1). Nil for a name the game doesn't know.
    public static func code(of name: String) -> Int? {
        if let index = mouseNames.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { return 513 + index }
        return scancodes.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    /// The name for such a number, or nil for 0 (unbound) and codes the launcher can't name.
    public static func name(code: Int) -> String? {
        if (513...517).contains(code) { return mouseNames[code - 513] }
        return scancodeNames[code]
    }

    /// SDL_Scancode values (the USB HID usage) for every key the table above names.
    private static let scancodes: [String: Int] = {
        var codes: [String: Int] = [:]
        for (i, letter) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { codes[String(letter)] = 4 + i }
        for (i, digit) in "1234567890".enumerated() { codes[String(digit)] = 30 + i }
        for i in 1...12 { codes["F\(i)"] = 57 + i }
        for i in 1...9 { codes["Keypad \(i)"] = 88 + i }
        let others: [String: Int] = [
            "Return": 40, "Escape": 41, "Backspace": 42, "Tab": 43, "Space": 44, "-": 45, "=": 46, "[": 47, "]": 48,
            "\\": 49, ";": 51, "'": 52, "`": 53, ",": 54, ".": 55, "/": 56, "CapsLock": 57,
            "Insert": 73, "Home": 74, "PageUp": 75, "Delete": 76, "End": 77, "PageDown": 78,
            "Right": 79, "Left": 80, "Down": 81, "Up": 82, "Numlock": 83,
            "Keypad /": 84, "Keypad *": 85, "Keypad -": 86, "Keypad +": 87, "Keypad Enter": 88, "Keypad 0": 98, "Keypad .": 99,
            "Keypad =": 103, "F13": 104, "F14": 105, "F15": 106,
            "Left Ctrl": 224, "Left Shift": 225, "Left Alt": 226, "Left GUI": 227,
            "Right Ctrl": 228, "Right Shift": 229, "Right Alt": 230, "Right GUI": 231,
        ]
        codes.merge(others) { a, _ in a }
        return codes
    }()

    private static let scancodeNames: [Int: String] = Dictionary(scancodes.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })

    /// The modifier keys, which macOS reports as flag changes rather than key presses.
    public static let modifierKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62]
}
