<#
.SYNOPSIS
  Runs the unit tests (spec/) with busted under Lua 5.1, the game's version.

.DESCRIPTION
  Uses busted from WSL. One-time setup, in the Ubuntu (WSL) terminal:
    sudo apt install lua5.1 luarocks
    sudo luarocks install busted

.EXAMPLE
  .\scripts\test.ps1
#>
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

# The repo's path as WSL sees it (C:\Users\... -> /mnt/c/Users/...)
$drive = $root.Substring(0, 1).ToLower()
$wslPath = "/mnt/$drive" + $root.Substring(2).Replace("\", "/")

wsl -e sh -c "command -v busted >/dev/null || { echo 'busted is not installed in WSL: see scripts/test.ps1'; exit 2; }; cd '$wslPath' && busted --lua=lua5.1"
exit $LASTEXITCODE
