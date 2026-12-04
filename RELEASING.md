# Releasing Whirka's Macro Manager

Releases are built and uploaded by GitHub Actions when a version tag (`v*`) is pushed.
The [BigWigs packager](https://github.com/BigWigsMods/packager) does the packaging and the CurseForge upload.

## Where things are

| What | Where |
| --- | --- |
| CurseForge project | Not created yet. Its ID goes in the TOC as `## X-Curse-Project-ID: <id>` |
| GitHub repo | https://github.com/whirka/WoW-WhirkasMacroManager |
| Workflow | `.github/workflows/release.yml` |
| Packager settings | `.pkgmeta`: package name, changelog file, files left out of the zip |
| CurseForge token | GitHub repository secret `CFAPIKEY`. The workflow passes it to the packager as `CF_API_KEY`. |
| Release notes | `CHANGELOG.md`, shown on CurseForge for each file |
| Project page text | `docs/curseforge-description.md`, pasted into CurseForge by hand |
| Project logo | `media/icon-400.png`, drawn by `scripts/make-icon.ps1` |

## Versions

- Versions follow `MAJOR.MINOR.PATCH`, and the tag is the version with a `v` in front: `v0.1.0`.
- Bug fixes bump PATCH, new features bump MINOR.
- The TOC says `## Version: @project-version@`. The build replaces this with the tag, so the version is never edited by hand.
- Builds between tags (local builds) are labelled by `git describe`, e.g. `v0.1.0-2-g746671e`: two commits after v0.1.0. A `-dirty` suffix means there were uncommitted changes.
- Tags containing `-beta` or `-alpha` (`v0.2.0-beta1`) are uploaded to CurseForge as beta or alpha files.

## Each release

1. **Check it works.** Install your build and test it in the game:
   ```powershell
   .\scripts\build.ps1 -InstallTo "<game folder>\Interface\AddOns"
   ```
   Then `/reload`. Fully restart the game instead if a file was added or the TOC changed.
2. **Run the checks.** The release runs both and stops on any failure, so run them first:
   ```powershell
   .\scripts\check.ps1   # luacheck: 0 warnings expected
   .\scripts\test.ps1    # busted, through WSL
   ```
3. **Write the release notes.** Add a `## vX.Y.Z` section at the top of `CHANGELOG.md`. Write it for players: what changed or was fixed, not how.
4. **Commit, tag and push:**
   ```powershell
   git add -A
   git commit -m "Release vX.Y.Z"
   git tag vX.Y.Z
   git push origin main
   git push origin vX.Y.Z
   ```
5. **Watch the run** on the repo's Actions page. The steps are: lint, unit tests, package, upload to CurseForge, attach the zip to a GitHub release.
6. **Check CurseForge.** The file appears under the project's Files. It may say "under review" for a while; that's CurseForge's moderation and normal.
7. **If the release changed what the addon does, update the project page:** edit `docs/curseforge-description.md`, commit it, and paste it into the description on CurseForge.

## If a release fails

- **Lint or tests fail:** nothing was uploaded. Fix the problem, then move the tag to the fixed commit:
  ```powershell
  git tag -d vX.Y.Z
  git push origin :refs/tags/vX.Y.Z
  git tag vX.Y.Z
  git push origin vX.Y.Z
  ```
  Only do this for a tag whose upload never happened. Once a version is on CurseForge, fix forward with the next version instead.
- **Game-version error from the packager:** it couldn't map `## Interface: 16001` to a CurseForge game version. Name the version in `release.yml` (the `args: -g ...` line is there, commented out), using the game version the CurseForge project lists.
- **401 / 403 from CurseForge:** the `CFAPIKEY` secret is missing, wrong or expired. Make a new token at https://authors.curseforge.com/account/api-tokens and replace the secret (GitHub: Settings > Secrets and variables > Actions).
- **No upload, but a GitHub release appeared:** the token didn't reach the packager. Check the secret's name is `CFAPIKEY`.

## Uploading by hand

Without GitHub Actions, build the zip locally and upload it on the project's **Files > Upload File** page:

```powershell
.\scripts\build.ps1 -Version vX.Y.Z
```

The zip is `.release\WhirkasMacroManager-vX.Y.Z.zip`. Pick the game version from CurseForge's list, and paste the version's `CHANGELOG.md` section as the notes. Still tag the commit, so the repo records what was released.

## One-time setup (to do before the first release)

1. Name: Whirka's Macro Manager (chosen by the user). Renaming after the first release means players lose their backups (see CLAUDE.md for what a rename touches).
2. **Create the CurseForge project**, and add its ID to the TOC as `## X-Curse-Project-ID: <id>`.
3. GitHub repo `whirka/WoW-WhirkasMacroManager` (created; push `main`).
4. **Store a CurseForge API token** as the repository secret `CFAPIKEY`.
5. **Upload the logo**, `media/icon-400.png`, and paste `docs/curseforge-description.md` into the project's description.
