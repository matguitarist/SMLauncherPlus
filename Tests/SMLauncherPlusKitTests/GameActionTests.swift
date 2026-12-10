import Foundation
import LauncherKit
import Testing
@testable import SMLauncherPlusKit

/// SuperMetroidRecomp 0.4.16: Fire missile in config.ini's [Controller], mouse buttons as keys,
/// the right stick's distinct weapon positions, and the Gameplay Diagnostics switch.
@Suite struct GameActionTests {
    @Test func keyNamesAndMouseButtonsHaveTheGamesNumbers() {
        #expect(SDLKeyName.code(of: "A") == 4)
        #expect(SDLKeyName.code(of: "Space") == 44)
        #expect(SDLKeyName.code(of: "right shift") == 229)
        #expect(SDLKeyName.code(of: "Mouse1") == 513)
        #expect(SDLKeyName.code(of: "Mouse5") == 517)
        #expect(SDLKeyName.name(code: 513) == "Mouse1")
        #expect(SDLKeyName.name(code: 0) == nil)
        // Every key a Mac keyboard can press has a number, and back.
        for code in 0...127 {
            guard let name = SDLKeyName.name(macKeyCode: UInt16(code)) else { continue }
            let number = SDLKeyName.code(of: name)
            #expect(number != nil, "\(name)")
            #expect(number.flatMap(SDLKeyName.name(code:)) == name)
        }
    }

    @Test func macMouseButtonsGetTheGamesNames() {
        #expect(SDLKeyName.name(macMouseButton: 0) == "Mouse1")
        #expect(SDLKeyName.name(macMouseButton: 1) == "Mouse3")
        #expect(SDLKeyName.name(macMouseButton: 2) == "Mouse2")
        #expect(SDLKeyName.name(macMouseButton: 4) == "Mouse5")
        #expect(SDLKeyName.name(macMouseButton: 5) == nil)
    }

    @Test func padBindingsUseRecompUIsNumbers() {
        #expect(PadBinding.binding(forButton: "A") == 1)
        #expect(PadBinding.binding(forButton: "rb") == 11)
        #expect(PadBinding.binding(forButton: "R2") == 111)
        #expect(PadBinding.button(for: 14) == "DpadLeft")
        #expect(PadBinding.button(for: 1384) == nil)
        #expect(PadBinding.isValid(1384) && PadBinding.isValid(111) && !PadBinding.isValid(999) && !PadBinding.isValid(33))
    }

    @Test func fireMissileIsUnboundUntilChosenAndWritesOnlyItsLines() {
        var config = IniFile(text: ControlsTests.config)
        var keybinds = IniFile(text: ControlsTests.keybinds, keyWidth: 7)
        var settings = ControlSettings(config: config, keybinds: keybinds)
        #expect(settings.missileKey == 0 && settings.missilePad == 0)
        settings.missileKey = 513
        settings.missilePad = 111
        settings.apply(config: &config, keybinds: &keybinds)
        #expect(config.value("Action1Key", in: "Controller") == "513")
        #expect(config.value("Action1Pad", in: "Controller") == "111")
        #expect(config.text.hasPrefix(ControlsTests.config))
        #expect(ControlSettings(config: config, keybinds: keybinds) == settings)
    }

    @Test func aValueTheGameRefusesReadsAsUnbound() {
        let config = IniFile(text: ControlsTests.config + "\n[Controller]\nAction1Key = 512\nAction1Pad = 999\n")
        let settings = ControlSettings(config: config, keybinds: IniFile(text: ControlsTests.keybinds))
        #expect(settings.missileKey == 0 && settings.missilePad == 0)
    }

    @Test func aKeySharedWithFireMissileIsFound() {
        var settings = ControlSettings()
        settings.missileKey = SDLKeyName.code(of: "Z")!
        #expect(settings.buttonsSharingMissileKey == [.b])
    }

    static let radial = #"""
    format_version = 1
    id = "test.controls"
    version = "1.0.0"

    [[feature]]
    id = "layout"
    name = "Positions"
    distinct_options = "beam, missile"

    [[option]]
    feature = "layout"
    id = "beam"
    label = "Beam position"
    type = "choice"
    default = "up"
    [[option.choice]]
    value = "up"
    label = "Up"
    [[option.choice]]
    value = "left"
    label = "Left"

    [[option]]
    feature = "layout"
    id = "missile"
    label = "Missile position"
    type = "choice"
    default = "left"
    [[option.choice]]
    value = "up"
    label = "Up"
    [[option.choice]]
    value = "left"
    label = "Left"
    """#

    @Test func distinctOptionsSwapInsteadOfMatching() throws {
        let package = try #require(ModCatalog.parseManifest(Self.radial))
        let feature = package.features[0]
        #expect(feature.distinctOptions == ["beam", "missile"])
        var state = ModState()
        let swapped = state.setValue("left", of: feature.options[0], in: feature)
        #expect(swapped.map(\.id) == ["missile"])
        #expect(state.value(of: feature.options[0], in: feature) == "left")
        #expect(state.value(of: feature.options[1], in: feature) == "up")
        #expect(feature.options[1].label(of: "up") == "Up")
    }

    @Test func gameplayDiagnosticsIsOnUntilTurnedOff() throws {
        let game = FileManager.default.temporaryDirectory.appending(path: "SMLauncherPlus-diag-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: game) }
        let video = "[SuperMetroidVideo]\nEnhancedRenderer=1\nAspect=Fit\nHudAnchored=0\n"
        try Data(video.utf8).write(to: game.appending(path: "sm-video.ini"))
        #expect(GameplayDiagnostics.isOn(game: game))
        try GameplayDiagnostics.set(false, game: game)
        #expect(!GameplayDiagnostics.isOn(game: game))
        #expect(try String(contentsOf: game.appending(path: "sm-video.ini"), encoding: .utf8) == video + "ReplayRecording=0\n")
        #expect(GameplayDiagnostics.isSupported(gameVersion: "0.4.16") && GameplayDiagnostics.isSupported(gameVersion: "0.5.0"))
        #expect(!GameplayDiagnostics.isSupported(gameVersion: "0.4.11"))
    }
}
