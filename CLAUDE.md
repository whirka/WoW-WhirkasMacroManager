# Whirka's Macro Manager

A WoW addon: back up, export, import and share macros. Players send macros to each other through addon messages (both need the addon); anyone can import an export string. Author name: Whirka. The name was chosen by the user. The repo folder is still `MacroManager`, but the addon (TOC, game folder, zip) is `WhirkasMacroManager`, its saved data `WhirkasMacroManagerDB`, and its addon message prefix `WhirkasMacroMgr` (prefixes are at most 16 characters). Renaming again after a release would lose players' backups; a rename touches the TOC file name and title, the folder, `WhirkasMacroManagerDB`, the `WhirkasMacroManager*` frame names, the prefix (`Comm.lua`), `/mm` and `/wmm`, the scripts' `$name`, `.pkgmeta` and the docs.

- **Client:** "WoW Forever", interface `16001`, Lua 5.1. Its API is mostly retail's, but not all; check before assuming a retail function exists. Call the `C_*` version when it exists and fall back to the old global (see `Comm.lua`'s addon message helpers). Keep doing that.
- **Safety first:** received or pasted text is never run (no `loadstring`): it's parsed by `Codec.Decode`, which checks a checksum and cleans every field. Nothing reaches the player's macros except through the review window (`ns.Review`), which takes a backup (`ns.TakeBackup("before", ...)`) and asks before replacing or deleting anything. Keep every new import path going through it.

## Compatibility rules

Players keep export strings for years and carry backups across versions. Every release must still read everything an older release wrote:
- **Never remove an old decoder.** A changed export or message format gets a new prefix number (`!MM3!`, ...); `Codec.Decode` keeps reading every older number. Each format has a fixture in `spec/codec_spec.lua`: a real string made by the version that introduced it, which must keep importing. Add one when adding a format; never change or delete one.
- **A change to how saved data is laid out comes with a conversion.** `Logic.FillDefaults` only adds missing settings. If backups, the inbox or any setting change shape (a renamed field, a different table layout), convert old saved data at load (in `InitDB`, Core.lua), keyed on a saved data version number (add `dataVersion` when the first conversion is needed), and add a test that loads data in the old shape. Never drop data a conversion doesn't understand.

## Files

| File | What |
| --- | --- |
| `WhirkasMacroManager.toc` | Load order: Libs (LibStub, LibDeflate), Defaults, Codec, Logic, Core, Dialog, Widgets, Macros, Backup, Storage, Comm, Review, UI. |
| `Libs/` | Bundled libraries, copied unchanged: LibStub (public domain) and LibDeflate 1.0.2 (zlib licence), from Questie's copies. Not linted. Never edit them; to update, replace the file with a newer release. |
| `Defaults.lua` | Default settings. `ns.LIST_KEYS` are lists, filled only when missing (never merged). |
| `Codec.lua` | **No game API** (only LibDeflate), unit-tested. Base64, Adler-32, length-prefixed fields, `Encode` / `Decode` of export strings, `CleanMacro`, `Fingerprint`. |
| `Logic.lua` | **No game API**, unit-tested. `PlanImport` (what an import does), backup pruning, addon message `Build` / `Parse`, the send throttle, name helpers. Put new testable logic here. |
| `Core.lua` | Saved data, `ns.Print` / `ns.Log`, `ns.CharKey`, `/mm`. Other files run setup through `ns.OnLoad(fn)`. |
| `Dialog.lua` | Its own confirmation dialog (`ns.Confirm`, `ns.ConfirmYesNo`), from Bag Bouncer: one at a time, queued. |
| `Widgets.lua` | Window, button, checkbox, cycle button, list rows, scrolling list, multi-line text box, macro tooltip. |
| `Macros.lua` | Reading macros (`ns.ReadMacros`) and carrying out an import plan (`ns.ApplyPlan`). |
| `Backup.lua` | Backups: automatic at login / logout when changed, by hand, before every import. |
| `Storage.lua` | Storage (macros moved out of the game's list to free slots) and sets (named groups of macros to load later). |
| `Comm.lua` | Sending and receiving macros: offer, accept, throttled parts, inbox. |
| `Review.lua` | The text window (export / paste) and the review window (every import, restore, load of a set and put-back from storage). |
| `UI.lua` | The main window (Macros, Storage, Sets, Backups, Inbox, Settings tabs; `TickList` is the searchable checkbox list), the send dialog, the Options > AddOns entry. |
| `spec/` | busted tests. `load_spec.lua` loads every TOC file against stand-ins for the game, and sends macros between pretend players. |

Saved data is account-wide, in `WhirkasMacroManagerDB`: settings, `backups` (newest first, each with its macros), `inbox` (received export strings), `sets`, `storage` and `log`.

## Commands

```powershell
.\scripts\check.ps1   # luacheck, must report 0 warnings
.\scripts\test.ps1    # busted under Lua 5.1, through WSL
.\scripts\build.ps1 -InstallTo "<game folder>\Interface\AddOns"   # build and install into the game
.\scripts\make-icon.ps1   # redraw media\icon-400.png
```

Machine-specific paths (the game folder, the account folder) are in `CLAUDE.local.md`, which isn't committed. Keep personal details out of committed files.

- **Edit this repo, never the installed copy** in the game folder. Install with `build.ps1 -InstallTo`.
- **Reloading:** `/reload` picks up changed files. Adding a file or changing the TOC needs a full game restart; tell the user which one applies.
- **New game functions:** add each one the addon starts using to `read_globals` in `.luacheckrc`.
- **Planning notes** are in `docs/Planning/`, which is git-ignored. Never commit them.
- **Releasing:** see [RELEASING.md](RELEASING.md). Only tag or push when the user asks.

## How it works

- **Export strings:** `!MM2!` + base64 + `!`. Inside the base64: `Pack` fields `MM`, format `1`, the count, then one packed `{ name, icon, scope a/c, body }` per macro (later versions may add fields: old ones ignore them), compressed with `LibDeflate:CompressZlib` at `Codec.LEVEL` (9). zlib's own Adler-32 catches damage (`DecompressZlib` gives nil). Typical sets shrink 3-5x; a worst-case full set (138 macros of 255 letters) takes about 130 ms to compress at level 9 in Lua 5.1 (25 ms at level 5, 7% bigger), and under 10 ms to decompress. `MAX_TEXT` / `MAX_RAW` cap the text before and after decompressing. The first format, `!MM1!` (the same fields, uncompressed, with `Codec.Checksum` after them), is still read: `Codec.EncodeV1`, also the fallback if LibDeflate is missing. Whitespace and text around the export are ignored, so line-wrapped pastes work. A changed format gets a new prefix number (`!MM3!`); older versions then say "made by a newer version". Base64 rather than LibDeflate's 8-bit addon-channel encoding, because it's one format for exports and messages and it's unknown whether this client's addon messages carry every byte.
- **Macros:** account macros are indexes 1..`MAX_ACCOUNT_MACROS`, character macros after. The game keeps each sorted by name, so indexes move on every change: `ApplyPlan` finds each macro again by name and text right before changing it (deletes only an exact match). Changing macros is refused in combat.
- **Imports** (`Logic.PlanImport`): per macro, the same name and text (and icon) → "you have it already"; same name → replace / rename ("Name 2") / skip, as chosen; else new. No room → skipped. Restoring a backup can be "exact": also deletes the player's macros the backup doesn't have (only in the target scope), which forces replace. Macros over 255 letters are marked, never cut. Macros using `/run`, `/script`, `/console`, `/dump`, `/tinspect` or `/click` are flagged with a warning.
- **Backups:** `fingerprint` (Codec) tells whether macros changed since the character's last backup. Automatic ones (`auto`, `before`) are pruned to `keepAutoBackups` per character; `manual` ones (by hand, or "Keep") never are. No automatic backup when the game reports zero macros (they may not be loaded yet).
- **Comparing a backup** (Compare / restore): the review window in restore mode also lists the player's macros the backup doesn't have (`plan.unmatched`: "only in yours", staying or deleted with exact), and a replacement's tooltip shows the player's current text (`outcome.old`).
- **Storage:** moving takes a backup, saves copies (`Logic.Keep`, plus `time` and `char`), then deletes the macros (exact matches only). Putting back is a review import; `onDone(imported)` gets the original entries that are now in the game, and only those leave storage. Macros leave the action bars when moved; putting back doesn't restore bar positions.
- **Sets:** `{ name, time, macros }`, names unique ignoring case (saving over one asks). Loading is a review import with "replace" as the starting choice.
- **Search** (`Logic.Filter`): name or text, any case, plain text (not a pattern). "Tick all" ticks only what's shown.
- **Sending** (`Comm.lua`, prefix `WhirkasMacroMgr`): offer `O` (whisper, or party / raid / guild), answer `A` / `N` / `B`; each accepter gets the export string whispered in 220-character parts `D`, through a queue throttled to 8 at once then 1 a second; the receiver decodes it like a paste and answers `K` / `F`. Offers time out after 90 s, stalled transfers after 45 s. One transfer per sender at a time. Received text goes to the inbox, never straight into macros. The `acceptFrom` setting declines offers without asking.
- **Text from other players** (names, macro text) is shown through `Logic.Plain`, which doubles `|` so it can't inject colour codes, links or textures.

## Not yet verified in the game

Written from retail's API and not yet tested on this client; check these first when testing:
- `GetMacroInfo`'s icon for a macro with the "?" icon: retail may return the current spell's icon, which a backup would then freeze.
- Whether the name / text limits (16 / 255) count letters or bytes (`Codec.MAX_NAME`, `MAX_BODY`).
- `CreateMacro` / `EditMacro` taking a texture file ID, and the bare name `INV_Misc_QuestionMark`.
- `C_ChatInfo.SendAddonMessage`'s return value and real throttle on this client (the queue assumes about 10 at once, then 1 a second), and the `CHAT_MSG_ADDON` sender format (`Name-Realm`?).
- `GetMacroInfo` still answering at `PLAYER_LOGOUT` (the logout backup).
- The frame templates: `BasicFrameTemplateWithInset` (there's a fallback), `UIPanelScrollFrameTemplate`, `InputBoxTemplate`, `UICheckButtonTemplate`; pasting a long export into the multi-line box.

## How the game behaves (from Bag Bouncer; don't re-try what failed)

- **Never open the game's Settings window from addon code** (`Settings.OpenToCategory`): it taints the window, and closing it then hits the Gamepad UI's protected `SetPreferredGamepadInteractTarget` (ADDON_ACTION_FORBIDDEN). `/mm` opens `WhirkasMacroManagerWindow`; the Options > AddOns page only has a button that opens it. Don't write fields onto Blizzard objects (e.g. the settings category) either.
- **Never use the game's StaticPopup dialogs** (or `StaticPopupDialogs`, or `UISpecialFrames`): with the Gamepad UI on they cause the same taint. Every question goes through `ns.Confirm` / `ns.ConfirmYesNo` (Dialog.lua), and windows close with their buttons, not Escape.
- **The AddOns list and saved variables are only written at `/reload` or logout.**

## Debugging with the user

- **Saved files:** ask the user to `/reload`, then read the saved file. Nothing reaches disk until a `/reload` or logout.
  - Settings, backups, inbox and `log` (chat output plus `ns.Log` lines): `<game folder>\WTF\Account\<account>\SavedVariables\WhirkasMacroManager.lua`
  - Lua errors (BugSack): `<game folder>\WTF\Account\<account>\SavedVariables\!BugGrabber.lua`
  - The real paths are in `CLAUDE.local.md`.
- **`/mm log`** shows recent activity, including failed macro changes and failed addon messages.
- **Testing sending alone:** two accounts, or a friend with the addon. A whisper to a player without the addon just times out ("No answer from ...").

## Conventions

- **Files:** UTF-8 without a BOM (the game and luacheck both choke on a BOM). Tabs for indentation in Lua.
- **Windows PowerShell 5.1 quirks:**
  - `Set-Content`/`Out-File` can add a BOM, so write files with `[IO.File]::WriteAllText(path, text, (New-Object Text.UTF8Encoding $false))` or the Write tool.
  - Multi-line `git commit -m` doesn't survive; write the message to a file and use `git commit -F`.
  - Embedded double quotes get mangled when passed to `wsl`; put WSL commands in a script file.
- **Commits:** end commit messages with the `Co-Authored-By` line. Don't push or tag unless asked.
- **Writing for the user:** write user-facing text (chat output, CHANGELOG, CurseForge description, the windows) for players, in plain language.
