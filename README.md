# Whirka's Macro Manager

Back up, export, import and share your macros in World of Warcraft. Backups happen on their own at login and logout when your macros have changed. Export any macros as a text string anyone with the addon can import, or send them straight to another player who has Whirka's Macro Manager. Everything you import is reviewed first, and your macros are backed up before anything changes.
Everything is in Whirka's Macro Manager's window: `/mm`.

## Layout

| Path | What |
| --- | --- |
| `WhirkasMacroManager.toc`, `*.lua` | The addon (what ships) |
| `Libs/` | Bundled libraries: LibStub, LibDeflate (compression) |
| `.pkgmeta` | BigWigs packager settings (what's left out of the zip, changelog) |
| `.github/workflows/release.yml` | Builds and uploads a release when a `v*` tag is pushed |
| `scripts/build.ps1` | Builds the same zip locally |
| `scripts/check.ps1`, `.luacheckrc` | Lint (luacheck) |
| `scripts/test.ps1`, `spec/`, `.busted` | Unit tests (busted, through WSL) |
| `scripts/make-icon.ps1` | Draws the logo, `media/icon-400.png` |
| `CHANGELOG.md` | Release notes shown on CurseForge |
| `RELEASING.md` | How to release |
| `CLAUDE.md` | Notes for Claude Code: how the addon works, and the rules that follow |
| `docs/`, `media/` | CurseForge project page text and logo |

## Developing

Build and copy straight into the game:

```powershell
.\scripts\build.ps1 -InstallTo "<game folder>\Interface\AddOns"
```

Then `/reload` in game (a full restart the first time, or after adding a file).

Lint before building (needs [luacheck](https://github.com/lunarmodules/luacheck/releases) on the PATH):

```powershell
.\scripts\check.ps1
```

Settings are in `.luacheckrc`. When the addon starts using a new game function, add it to `read_globals` there. Releases run the same check and stop on any warning.

Unit tests (`spec/`) cover what doesn't need the game: the export format (base64, checksum, damaged or cut-short text), what an import or restore does to your macros, backup pruning, and the addon message format and throttle. A smoke test loads every file against stand-ins for the game, and sends macros between pretend players over a fake addon-message channel. They run with [busted](https://lunarmodules.github.io/busted/) under Lua 5.1, through WSL. One-time setup in the Ubuntu terminal:

```
sudo apt install lua5.1 luarocks
sudo luarocks install busted
```

Then:

```powershell
.\scripts\test.ps1
```

Logic that's testable outside the game goes in `Codec.lua` and `Logic.lua`, which use no game API (Codec uses the bundled LibDeflate).

## Releasing to CurseForge

Push a version tag (`git tag v0.1.0`, then `git push origin v0.1.0`). GitHub Actions lints, tests, builds and uploads it.
The full process, versioning, and what to do when a release fails are in [RELEASING.md](RELEASING.md).
