<#
.SYNOPSIS
  Installs and configures yt-dlp-scripts on Windows.

.DESCRIPTION
  1. Installs yt-dlp, ffmpeg and Deno with winget (skips anything already on PATH).
  2. Sets the CurrentUser execution policy to RemoteSigned if scripts are blocked.
  3. Adds `. "<repo>\yt-dlp.ps1"` to your PowerShell 7 and Windows PowerShell 5.1 profiles.
  4. Adds <repo>\bin to your user PATH so dlsong, dlplaylist, ... work in CMD.

  Safe to run more than once. Run it from a normal (non-admin) PowerShell window.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\install.ps1
.EXAMPLE
  .\install.ps1 -SkipDeps          # only configure profile + PATH
.EXAMPLE
  .\install.ps1 -Uninstall         # remove profile lines and PATH entry (keeps yt-dlp/ffmpeg)
#>
param(
  [switch]$SkipDeps,
  [switch]$SkipProfile,
  [switch]$SkipPath,
  [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$repo   = $PSScriptRoot
$script = Join-Path $repo 'yt-dlp.ps1'
$bin    = Join-Path $repo 'bin'
$marker = '# yt-dlp-scripts'
$docs   = [Environment]::GetFolderPath('MyDocuments')
$profiles = @(
  (Join-Path $docs 'PowerShell\Microsoft.PowerShell_profile.ps1'),        # PowerShell 7+
  (Join-Path $docs 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1')  # Windows PowerShell 5.1
)

function Write-Step([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }
function Write-Ok([string]$Text)   { Write-Host "    $Text" -ForegroundColor Green }
function Write-Note([string]$Text) { Write-Host "    $Text" -ForegroundColor Yellow }

function Update-SessionPath {
  $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $user    = [Environment]::GetEnvironmentVariable('Path', 'User')
  $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Get-UserPathEntries {
  $user = [Environment]::GetEnvironmentVariable('Path', 'User')
  if (-not $user) { return @() }
  return @($user -split ';' | Where-Object { $_ })
}

function Set-UserPathEntries([string[]]$Entries) {
  [Environment]::SetEnvironmentVariable('Path', ($Entries -join ';'), 'User')
}

function Remove-ProfileLines([string]$ProfilePath) {
  if (-not (Test-Path -LiteralPath $ProfilePath)) { return $false }
  $lines = @(Get-Content -LiteralPath $ProfilePath)
  $kept  = @($lines | Where-Object { $_ -notlike "*$marker*" })
  if ($kept.Count -eq $lines.Count) { return $false }
  Set-Content -LiteralPath $ProfilePath -Value $kept -Encoding UTF8
  return $true
}

# -- Uninstall ------------------------------------------------------------------
if ($Uninstall) {
  Write-Step 'Removing profile lines'
  foreach ($p in $profiles) {
    if (Remove-ProfileLines $p) { Write-Ok "Cleaned $p" }
  }
  Write-Step 'Removing bin folder from user PATH'
  $entries = Get-UserPathEntries
  $kept = @($entries | Where-Object { $_.TrimEnd('\') -ne $bin.TrimEnd('\') })
  if ($kept.Count -ne $entries.Count) { Set-UserPathEntries $kept; Write-Ok "Removed $bin" }
  Write-Host ''
  Write-Host 'Done. yt-dlp, ffmpeg and Deno were left installed. To remove them:' -ForegroundColor Green
  Write-Host '  winget uninstall yt-dlp.yt-dlp ; winget uninstall Gyan.FFmpeg ; winget uninstall DenoLand.Deno'
  return
}

# -- 1. Dependencies ------------------------------------------------------------
if (-not $SkipDeps) {
  Write-Step 'Installing dependencies with winget'
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Note 'winget not found. Install "App Installer" from the Microsoft Store, or install manually:'
    Write-Note '  https://github.com/yt-dlp/yt-dlp/releases  +  https://www.gyan.dev/ffmpeg/builds/  +  https://deno.com'
  } else {
    $deps = @(
      @{ Cmd = 'yt-dlp'; Id = 'yt-dlp.yt-dlp';  Why = 'the downloader' },
      @{ Cmd = 'ffmpeg'; Id = 'Gyan.FFmpeg';    Why = 'audio conversion, cover art, tags' },
      @{ Cmd = 'deno';   Id = 'DenoLand.Deno';  Why = 'JavaScript runtime yt-dlp needs for YouTube' }
    )
    foreach ($d in $deps) {
      if (Get-Command $d.Cmd -ErrorAction SilentlyContinue) {
        Write-Ok "$($d.Cmd) already installed - skipping"
        continue
      }
      Write-Host "    Installing $($d.Id) ($($d.Why))..."
      winget install --id $d.Id --exact --source winget --accept-source-agreements --accept-package-agreements
      if ($LASTEXITCODE -ne 0) { Write-Note "winget returned $LASTEXITCODE for $($d.Id) - check the output above." }
    }
    Update-SessionPath
  }
}

# -- 2. Execution policy ----------------------------------------------------------
Write-Step 'Checking PowerShell execution policy'
$policy = Get-ExecutionPolicy -Scope CurrentUser
$effective = Get-ExecutionPolicy
if ($effective -in @('Restricted', 'AllSigned') -and $policy -in @('Undefined', 'Restricted', 'AllSigned')) {
  Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
  Write-Ok 'CurrentUser policy set to RemoteSigned (lets your profile load local scripts)'
} else {
  Write-Ok "Effective policy is $effective - nothing to change"
}
# Files extracted from a downloaded ZIP carry a "downloaded from internet" mark
# that RemoteSigned refuses to run. Clear it for this repo's scripts.
Get-ChildItem -LiteralPath $repo -Recurse -Include *.ps1, *.cmd -File | Unblock-File

# -- 3. PowerShell profiles -------------------------------------------------------
if (-not $SkipProfile) {
  Write-Step 'Adding yt-dlp.ps1 to your PowerShell profiles'
  $line = ". `"$script`"  $marker"
  foreach ($p in $profiles) {
    $dir = Split-Path -Parent $p
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [void](Remove-ProfileLines $p)   # drop an old line (e.g. the repo moved)
    Add-Content -LiteralPath $p -Value $line -Encoding UTF8
    Write-Ok $p
  }
}

# -- 4. User PATH (for CMD) -------------------------------------------------------
if (-not $SkipPath) {
  Write-Step 'Adding bin folder to your user PATH (CMD support)'
  $entries = Get-UserPathEntries
  if ($entries | Where-Object { $_.TrimEnd('\') -eq $bin.TrimEnd('\') }) {
    Write-Ok 'Already on PATH'
  } else {
    Set-UserPathEntries (@($entries) + $bin)
    Write-Ok "Added $bin"
  }
  Update-SessionPath
}

# -- Summary ------------------------------------------------------------------------
Write-Host ''
Write-Step 'Check'
foreach ($c in 'yt-dlp', 'ffmpeg', 'deno') {
  $cmd = Get-Command $c -ErrorAction SilentlyContinue
  if ($cmd) { Write-Ok ("{0,-7} {1}" -f $c, $cmd.Source) } else { Write-Note ("{0,-7} NOT FOUND - open a new window, or install it manually" -f $c) }
}
Write-Host ''
Write-Host 'Installation finished. Open a NEW PowerShell or CMD window, then try:' -ForegroundColor Green
Write-Host '  dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"'
Write-Host ("Files go to: {0}" -f [Environment]::GetFolderPath('MyMusic'))
