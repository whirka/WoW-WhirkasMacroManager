<#
.SYNOPSIS
  Builds a CurseForge-ready zip of the addon, locally (no GitHub needed).

.DESCRIPTION
  Copies the files the TOC loads (plus Bindings.xml if there is one: the game
  loads it on its own) into .release\WhirkasMacroManager, fills in @project-version@,
  and zips it as .release\WhirkasMacroManager-<version>.zip: one top-level
  WhirkasMacroManager folder, as CurseForge and the game expect.

  The version is the git tag (git describe), e.g. v0.1.0, or v0.1.0-3-gabc123
  for commits after it; -Version overrides it.

.EXAMPLE
  .\scripts\build.ps1
  .\scripts\build.ps1 -Version 0.1.0
  .\scripts\build.ps1 -InstallTo "<game folder>\Interface\AddOns"
#>
param(
    [string]$Version,
    # Also copy the built addon into this AddOns folder (replacing the old copy)
    [string]$InstallTo
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$name = "WhirkasMacroManager"
$toc = Join-Path $root "$name.toc"

if (-not $Version) {
    # (fails in a repo with no commits yet: the version is then "dev")
    try { $Version = (git -C $root describe --tags --always --dirty 2>$null) } catch { $Version = $null }
    if (-not $Version) { $Version = "dev"; $global:LASTEXITCODE = 0 }
}
$Version = $Version.Trim()

# The files the TOC loads, plus the TOC and Bindings.xml
$files = @("$name.toc")
foreach ($line in Get-Content $toc) {
    $line = $line.Trim()
    if ($line -and -not $line.StartsWith("#")) { $files += $line }
}
if (Test-Path (Join-Path $root "Bindings.xml")) { $files += "Bindings.xml" }

$release = Join-Path $root ".release"
$stage = Join-Path $release $name
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null

foreach ($file in $files) {
    $src = Join-Path $root $file
    if (-not (Test-Path $src)) { throw "The TOC lists $file, but it doesn't exist." }
    $dst = Join-Path $stage $file
    New-Item -ItemType Directory -Force (Split-Path -Parent $dst) | Out-Null
    Copy-Item $src $dst
}

# Fill in the version (UTF-8 without BOM, as the game reads it)
$tocOut = Join-Path $stage "$name.toc"
$text = [IO.File]::ReadAllText($tocOut).Replace("@project-version@", $Version)
[IO.File]::WriteAllText($tocOut, $text, (New-Object Text.UTF8Encoding $false))

$zip = Join-Path $release "$name-$Version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
# (not Compress-Archive: Windows PowerShell 5.1 writes "\" into the zip's
# paths, which other unzippers and addon managers don't read as folders)
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::Open($zip, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in Get-ChildItem $stage -Recurse -File) {
        $entry = "$name/" + $file.FullName.Substring($stage.Length + 1).Replace("\", "/")
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, $entry,
            [IO.Compression.CompressionLevel]::Optimal)
    }
} finally {
    $archive.Dispose()
}
Write-Host "Built $zip ($($files.Count) files, version $Version)"

if ($InstallTo) {
    $target = Join-Path $InstallTo $name
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    Copy-Item $stage $target -Recurse
    Write-Host "Installed to $target (type /reload in game)"
}
