# Fix log

## 2026-12-25 The sidebar went blank when a game update was available

Symptom: with "SuperMetroidRecomp … is available" on the Play page, the sidebar was empty and the page ran under the title bar, at any usual window size.
Cause: the banner's text has `fixedSize(vertical:)`. The split view asks its columns for their smallest size at almost no width, and the text answered with one line per letter, so the columns were laid out taller than the window and the sidebar's rows ended up above it.
Fix: `ProfileSummary` uses `ScrollsWhenTall`, as the other launchers do since 2026-12-02. The self-test measures the sidebar at the smallest window size with each banner (`sidebarAtSmallestSize`).
Rule: A page that can grow (banners, errors) sits in a scroll view. Test it in its tallest state, at the smallest window size, and look at the sidebar too.

## 2026-12-24 The build could install an app with a broken signature

Symptom: `./build.sh` said "installed … (signed: …)", but the app's signature didn't verify.
Cause: the script took the first certificate listed, which can be listed and still not sign, and hid codesign's failure with `|| true`.
Fix: `build.sh` tries each certificate on a small file and uses the first that signs, stops when compiling, signing or verifying fails, and replaces the installed app only after that.
Rule: Never hide a signing failure. Verify the finished app before it replaces the one that works.

## 2026-12-09 A reinstall that fails leaves half a profile

Symptom: when reinstalling a profile failed (a file in it that couldn't be deleted), the profile lost most of its
files, saves included, and the build still reported "copy failed".
Cause: `ProfileBuilder.build` removed the old profile and then moved the new one in; `removeItem` deletes what it
can before it stops at the first file it can't, so the old profile was half gone before the move was even tried.
Fix: the new profile is swapped in with `FileManager.replaceItemAt`, keeping the old one as "<name>.old" until the
swap is done, then deleting it as far as it can. Checked in `ProfileBuilderTests.aReplaceThatFailsKeepsTheOldProfile`.
Rule: replace a folder by swapping it in one step (`replaceItemAt`), never by removing it first; and when you pass
a backup name, the URL `replaceItemAt` returns is the new item, not the backup.

## 2026-12-09 The launcher quits while opening a game log with "+infs"

Symptom: opening the log of a run whose line read "[host +infs] …" stopped the launcher with "Double value
cannot be converted to Int because it is either infinite or NaN".
Cause: the launcher's own log parser turned any "+<number>s" into a time with `Int(_:)`, which traps on
infinity, NaN and huge values.
Fix: `GameReport.parser` is LauncherKit's `GameLog.Parser`, which leaves such a time out; the copy is gone.
Checked in `GameReportTests.aBrokenTimeInTheLogDoesNotCrashTheLogSheet`.
Rule: never convert a number read from a file with `Int(_:)` without checking it is finite and in range;
a game's log is input, not a promise.

## 2026-12-04 Two weapons on the same right-stick direction

Symptom: with SuperMetroidRecomp 0.4.16's Custom right-stick positions, the Mods page let two
weapons take the same direction.
Cause: the manifest's new `distinct_options` key, which the game enforces, wasn't read.
Fix: `ModFeature.distinctOptions` is parsed, and `ModState.setValue` swaps: the weapon that held the
direction takes the old one, and the page says so. Checked in `GameActionTests` and the self-test
on the game's real manifest.
Rule: after a game update, diff every manifest key against what `parseManifest` reads; a new key
the launcher ignores is a rule the player can break.

## 2026-11-22 LCD Grid filter shows no grid in game

Symptom: picking LCD Grid in Settings › Display changed nothing visible, though config.ini held
`Shader = assets/shaders/lcd-grid.glslp`. CRT Soft's scanlines were missing too, and Sharp and Warm
Composite were about a third as strong as meant.
Cause: two things. LCD Grid's formula multiplied by `smoothstep(0.84, 0.96, cell)` where it meant
`1 - smoothstep(…)`, so it only dimmed the whole picture. And all four passes (from snesrecomp's
shared catalog) measured the input in texels: with the enhanced renderer the game hands a filter the
picture already upscaled (InputSize 768×672 at scale 3, wider in widescreen), so a "pixel" cell was
one screen pixel and the grid, scanlines and neighbor samples fell inside one SNES pixel.
Fix: each pass works in SNES pixels (`snesSize(InputSize)`, InputSize divided by its scale over 224
lines), and LCD Grid draws a one-screen-pixel line per cell with `fwidth`. `ShaderPassTests` renders
each pass through real OpenGL (Tests/Support/render_pass.c) at scale 1 and 3, 4:3 and widescreen.
Rule: a filter for an upscaled picture measures source pixels (InputSize over its scale), never
texels, and every filter is checked by rendering it, not by reading it.
