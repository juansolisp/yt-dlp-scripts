# Entry point used by the bin\*.cmd wrappers so the dl* commands work from CMD
# (and from anything else that can run a program: Explorer shortcuts, Task
# Scheduler, etc.). Loads yt-dlp.ps1 and runs one of its public functions.
#
#   pwsh -NoProfile -File yt-dlp-run.ps1 dlsong "https://..." [outdir]
param(
  [Parameter(Position = 0)][string]$Command,
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)

$allowed = @('dlsong', 'dlflac', 'dlvideo', 'dlplaylist', 'dlalbum', 'dlchannel', 'dlsearch', 'dlmix')
if ($allowed -notcontains $Command) {
  Write-Host "Unknown command '$Command'. Available: $($allowed -join ', ')" -ForegroundColor Red
  exit 2
}

# CMD's code page is often 437/850; switch the console to UTF-8 so titles with
# accents, Cyrillic, Japanese, etc. print correctly.
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }

. (Join-Path (Split-Path -Parent $PSScriptRoot) 'yt-dlp.ps1')

$global:LASTEXITCODE = 0
if ($Rest) { & $Command @Rest } else { & $Command }
exit $global:LASTEXITCODE
