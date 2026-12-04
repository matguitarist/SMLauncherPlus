import Foundation

/// recomp-ui's number for a controller binding, which config.ini's [Controller] action rows hold
/// (Action1Pad): 1 + an SDL controller button, 100 + 2 × an SDL axis (+ 1 for its positive side),
/// 1000 + a mask for buttons pressed together; 0 is unbound. From snesrecomp's host_pad_binding.h.
public enum PadBinding {
    /// The game's SnesHostPadBindingValid, without -1 (cleared), which the launcher writes as 0.
    public static func isValid(_ binding: Int) -> Bool {
        if binding == 0 { return true }
        if binding > 0 && binding < 100 { return binding <= 32 }
        if binding >= 100 && binding < 1000 { return (binding - 100) / 2 < 6 }
        return binding > 1000
    }

    /// The binding for a button in `[GamepadMap]`'s names ("A", "Lb", "L2", "DpadUp"), or nil.
    public static func binding(forButton name: String) -> Int? {
        table.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.binding
    }

    /// The button name for a binding, or nil for 0, combinations and stick directions.
    public static func button(for binding: Int) -> String? {
        table.first { $0.binding == binding }?.name
    }

    /// SDL_GameControllerButton + 1; the triggers are axes 4 and 5, pulled (positive).
    private static let table: [(name: String, binding: Int)] = [
        ("A", 1), ("B", 2), ("X", 3), ("Y", 4), ("Back", 5), ("Guide", 6), ("Start", 7), ("L3", 8), ("R3", 9),
        ("Lb", 10), ("Rb", 11), ("DpadUp", 12), ("DpadDown", 13), ("DpadLeft", 14), ("DpadRight", 15),
        ("L2", 100 + 2 * 4 + 1), ("R2", 100 + 2 * 5 + 1),
    ]
}
