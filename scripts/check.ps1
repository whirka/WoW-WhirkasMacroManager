<#
.SYNOPSIS
  Lints the addon's Lua files with luacheck (settings in .luacheckrc).
  Exits non-zero when there's a warning or error, so it can gate a build.

.EXAMPLE
  .\scripts\check.ps1
#>
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

$luacheck = (Get-Command luacheck -ErrorAction SilentlyContinue).Source
if (-not $luacheck) {
    $fallback = Join-Path $env:LOCALAPPDATA "Programs\luacheck\luacheck.exe"
    if (Test-Path $fallback) { $luacheck = $fallback }
    else { throw "luacheck not found: https://github.com/lunarmodules/luacheck/releases" }
}

Push-Location $root
try {
    & $luacheck .
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $code
