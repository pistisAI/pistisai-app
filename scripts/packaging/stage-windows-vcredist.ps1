# Stage the Windows VC++ runtime for packaging.
#
# Downloads + verifies VC_redist.x64.exe (for the installer payload) and copies
# the runtime DLLs next to the app executable (for a self-contained portable
# zip). Used by .github/workflows/build-desktop.yml; the shared logic lives in
# windows-vcredist-lib.ps1.
[CmdletBinding()]
param(
  [string]$RuntimeDir = '',
  [string]$RedistDir = '',
  [switch]$SkipRedistDownload,
  [switch]$SkipRuntimeDlls
)

$ErrorActionPreference = 'Stop'

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = (Resolve-Path (Join-Path $scriptRoot '..\..')).Path
. (Join-Path $scriptRoot 'windows-vcredist-lib.ps1')

if (-not $RuntimeDir) { $RuntimeDir = Join-Path $projectRoot 'build\windows\x64\runner\Release' }
if (-not $RedistDir) { $RedistDir = Join-Path $projectRoot 'build\windows\vcredist' }
if (-not [System.IO.Path]::IsPathRooted($RuntimeDir)) { $RuntimeDir = Join-Path $projectRoot $RuntimeDir }
if (-not [System.IO.Path]::IsPathRooted($RedistDir))  { $RedistDir  = Join-Path $projectRoot $RedistDir }

if (-not $SkipRedistDownload) {
  Get-VCRedistInstaller -RedistDir $RedistDir | Out-Null
}
if (-not $SkipRuntimeDlls) {
  Stage-VCRuntimeDlls -RuntimeDir $RuntimeDir
}
