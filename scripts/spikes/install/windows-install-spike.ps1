# WP-10a spike (issue #1350): Windows half. Attempts the same unattended
# install as linux-install-spike.sh and records every step (seconds, MiB on
# disk, status, note) in $Work\results.json, with raw logs under $Work\logs.
# Windows PowerShell 5.1 and PowerShell 7 both work. Nothing here is product
# code, and the script never stops at the first failure: a failed step is a
# finding, so it is recorded and the next step still runs.
#
# Usage: powershell -File scripts\spikes\install\windows-install-spike.ps1 -Work DIR
param(
  [string]$Work = (Join-Path $env:RUNNER_TEMP 'install-spike')
)
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
# Windows PowerShell 5.1 may default to old TLS; ask for 1.2 (and 1.3 where the runtime has it).
try {
  $tls = [Net.SecurityProtocolType]::Tls12
  if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') { $tls = $tls -bor [Net.SecurityProtocolType]::Tls13 }
  [Net.ServicePointManager]::SecurityProtocol = $tls
} catch { }
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..\..')
New-Item -ItemType Directory -Force -Path (Join-Path $Work 'logs') | Out-Null
$results = New-Object System.Collections.ArrayList

# Pins for the parts that are not Hermes (same as the Linux script).
$LlamaTag = 'b6000'
$LlamaUrl = "https://github.com/ggml-org/llama.cpp/releases/download/$LlamaTag/llama-$LlamaTag-bin-win-cpu-x64.zip"
$ModelRepo = 'ai/llama3.2'
$ModelTag = '1B-Q4_0'
$ModelSha = 'd09a21b91cf510e0a71724bf0d3427bf91189b0efa6372d182e8d42d40a7b9d8'
$TessdataBase = 'https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0'
# The pinned UB Mannheim direct installer URL (5.5.0.20241111) returned 404 on the
# runner (run 46976316592), so there is no direct download. Chocolatey is the
# primary source (its `tesseract` package is the UB Mannheim build), winget the fallback.

# Download with retries and a growing pause (5 s, 15 s). Rethrows the last error.
function Get-File([string]$Url, [string]$OutFile, [int]$Attempts = 3) {
  for ($n = 1; $n -le $Attempts; $n++) {
    try { Invoke-WebRequest $Url -OutFile $OutFile -UseBasicParsing; return }
    catch {
      if ($n -eq $Attempts) { throw }
      Write-Host "download attempt $n of $Attempts failed for $Url : $($_.Exception.Message)"
      Start-Sleep (5 * [math]::Pow(3, $n - 1))
    }
  }
}

function Get-MiB($path) {
  if (-not (Test-Path $path)) { return $null }
  $sum = (Get-ChildItem $path -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
  return [math]::Round(($sum / 1MB), 1)
}

# Run one step, time it, record ok/FAIL and the note it returns. $DiskPath is a
# path, or a scriptblock returning the path, evaluated after the body ran (for
# steps that change their install directory while running).
function Step([string]$Name, $DiskPath, [scriptblock]$Body) {
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  $status = 'ok'; $note = ''
  try { $note = & $Body } catch { $status = 'FAIL'; $note = $_.Exception.Message }
  $sw.Stop()
  if ($DiskPath -is [scriptblock]) { $DiskPath = & $DiskPath }
  $row = [ordered]@{
    stage = $Name; seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    MiB_on_disk = $(if ($DiskPath) { Get-MiB $DiskPath } else { $null })
    status = $status; note = "$note"
  }
  [void]$results.Add($row)
  Write-Host ("{0}`t{1}s`t{2}`t{3}`t{4}" -f $row.stage, $row.seconds, $row.MiB_on_disk, $row.status, $row.note)
}

function Fail-If($condition, $message) { if ($condition) { throw $message } }

# --- Context: admin rights and Defender ------------------------------------
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$defender = $null
try { $defender = Get-MpComputerStatus -ErrorAction Stop } catch { }
$context = [ordered]@{
  os = (Get-CimInstance Win32_OperatingSystem).Caption
  build = [Environment]::OSVersion.Version.ToString()
  runnerIsAdmin = $isAdmin
  defenderAvailable = [bool]$defender
  defenderRealTime = $(if ($defender) { $defender.RealTimeProtectionEnabled } else { $null })
  powershell = $PSVersionTable.PSVersion.ToString()
}

# --- Hermes: same steps as scripts/hermes/install-hermes.sh -----------------
$manifest = Get-Content (Join-Path $root 'assets\pistisai\hermes\supported-hermes.json') -Raw | ConvertFrom-Json
$venv = Join-Path $Work 'hermes-venv'
Step 'hermes-install' $venv {
  $py = (Get-Command python -ErrorAction Stop).Source
  & $py -m venv $venv; Fail-If ($LASTEXITCODE -ne 0) 'venv failed'
  $vpy = Join-Path $venv 'Scripts\python.exe'
  $dl = Join-Path $Work 'wheel'; New-Item -ItemType Directory -Force -Path $dl | Out-Null
  & $vpy -m pip download "$($manifest.package)==$($manifest.version)" --no-deps --only-binary=:all: --dest $dl --quiet
  Fail-If ($LASTEXITCODE -ne 0) 'pip download failed'
  $wheel = Get-ChildItem $dl -Filter *.whl
  Fail-If ($wheel.Count -ne 1) "expected one wheel, got $($wheel.Count)"
  $sha = (Get-FileHash $wheel[0].FullName -Algorithm SHA256).Hash.ToLower()
  Fail-If ($sha -ne $manifest.wheelSha256) "wheel SHA-256 mismatch: $sha"
  & $vpy -m pip install --quiet $wheel[0].FullName @($manifest.extraRequirements)
  Fail-If ($LASTEXITCODE -ne 0) 'pip install failed'
  $got = & $vpy -c "import importlib.metadata as m; print(m.version('$($manifest.package)'))"
  Fail-If ($got -ne $manifest.version) "installed $got, supported $($manifest.version)"
  "hermes-agent $got, SHA-256 verified, python $(& $vpy --version)"
}

Step 'hermes-health' $null {
  $hermes = Join-Path $venv 'Scripts\hermes.exe'
  Fail-If (-not (Test-Path $hermes)) 'hermes.exe missing'
  $hermesHome = Join-Path $Work 'hermes-home'; New-Item -ItemType Directory -Force -Path $hermesHome | Out-Null
  $env:HERMES_HOME = $hermesHome; $env:API_SERVER_ENABLED = 'true'
  $env:API_SERVER_KEY = 'psk_' + [guid]::NewGuid().ToString('N')
  $env:API_SERVER_HOST = $manifest.apiHost; $env:API_SERVER_PORT = '18642'
  $log = Join-Path $Work 'logs\hermes-gateway'
  $p = Start-Process $hermes -ArgumentList 'gateway', 'run' -PassThru -WindowStyle Hidden `
    -RedirectStandardOutput "$log.out.log" -RedirectStandardError "$log.err.log"
  try {
    $body = $null
    for ($i = 0; $i -lt 90 -and -not $body; $i++) {
      if ($p.HasExited) { throw "gateway exited with code $($p.ExitCode)" }
      try { $body = Invoke-RestMethod "http://127.0.0.1:18642/health" -TimeoutSec 2 } catch { Start-Sleep 1 }
    }
    Fail-If (-not $body) 'no /health answer in 90 s'
    Fail-If ($body.version -ne $manifest.version) "running version $($body.version)"
    "health: status=$($body.status) version=$($body.version) after about $i s"
  } finally { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
}

# --- Tesseract with eng + fra ----------------------------------------------
# Source 1: the Chocolatey `tesseract` package; source 2: winget. Both are
# machine-wide installs under Program Files, not per-user. The source that worked
# is written into the step note. The runner is an administrator, so this proves
# silence, not non-admin.
$tessDir = Join-Path $Work 'tesseract'
$tessSource = 'none'
Step 'tesseract-install' { $script:tessDir } {
  $errors = @()
  if (Get-Command choco -ErrorAction SilentlyContinue) {
    try {
      & choco install tesseract -y --no-progress --limit-output 2>&1 | Out-File (Join-Path $Work 'logs\tesseract-choco.log')
      $c = Join-Path $env:ProgramFiles 'Tesseract-OCR'
      Fail-If (-not (Test-Path (Join-Path $c 'tesseract.exe'))) "choco exit code $LASTEXITCODE, tesseract.exe missing"
      $script:tessDir = $c; $script:tessSource = 'chocolatey'
    } catch { $errors += "chocolatey: $($_.Exception.Message)" }
  }
  if ($script:tessSource -eq 'none' -and (Get-Command winget -ErrorAction SilentlyContinue)) {
    try {
      & winget install --id UB-Mannheim.TesseractOCR -e --silent --accept-package-agreements --accept-source-agreements 2>&1 | Out-File (Join-Path $Work 'logs\tesseract-winget.log')
      $c = Join-Path $env:ProgramFiles 'Tesseract-OCR'
      Fail-If (-not (Test-Path (Join-Path $c 'tesseract.exe'))) "winget exit code $LASTEXITCODE, tesseract.exe missing"
      $script:tessDir = $c; $script:tessSource = 'winget'
    } catch { $errors += "winget: $($_.Exception.Message)" }
  }
  Fail-If ($script:tessSource -eq 'none') ("no Tesseract source worked. " + ($errors -join ' | '))
  $ver = (& (Join-Path $script:tessDir 'tesseract.exe') --version 2>&1 | Select-Object -First 1)
  "source=$($script:tessSource); $ver" + $(if ($errors) { "; earlier failures: " + ($errors -join ' | ') } else { '' })
}
Step 'tesseract-langdata' (Join-Path $tessDir 'tessdata') {
  if ($tessSource -eq 'none') { throw 'skipped: no Tesseract engine was installed' }
  $td = Join-Path $tessDir 'tessdata'; New-Item -ItemType Directory -Force -Path $td | Out-Null
  foreach ($l in 'eng', 'fra') { Get-File "$TessdataBase/$l.traineddata" (Join-Path $td "$l.traineddata") }
  $langs = (& (Join-Path $tessDir 'tesseract.exe') --list-langs 2>&1) -join ' '
  Fail-If ($langs -notmatch 'fra') "fra not listed: $langs"
  "tessdata dir $td; $langs"
}

# OCR check on a committed fixture (one English line, one French line with accents).
# Run once with the tessdata_fast models installed above, and once with tessdata_best
# in a separate folder, to compare them. Both checks are strict. Language order is
# fra+eng: with eng+fra the accent "à" was read as "a" (local matrix in INSTALL_SPIKE.md).
function Test-Ocr([string]$TessdataDir) {
  if ($tessSource -eq 'none') { throw 'skipped: no Tesseract engine was installed' }
  $img = Join-Path $root 'scripts\spikes\install\fixtures\ocr-sample.png'
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  $text = (& (Join-Path $tessDir 'tesseract.exe') $img stdout --tessdata-dir $TessdataDir -l fra+eng 2>$null) -join ' '
  $norm = ($text -replace '\s+', ' ').Trim()
  $missing = @('Invoice total 125', 'Facture réglée à Québec') | Where-Object { $norm -notmatch [regex]::Escape($_) }
  Fail-If ($missing) "not recognised: $($missing -join ' | '); got: $norm"
  "recognised: $norm"
}
Step 'tesseract-ocr' $null { Test-Ocr (Join-Path $tessDir 'tessdata') }
$TessdataBestBase = 'https://raw.githubusercontent.com/tesseract-ocr/tessdata_best/4.1.0'
$bestDir = Join-Path $Work 'tessdata_best'
Step 'tesseract-ocr-best' { $bestDir } {
  New-Item -ItemType Directory -Force -Path $bestDir | Out-Null
  foreach ($l in 'eng', 'fra') { Get-File "$TessdataBestBase/$l.traineddata" (Join-Path $bestDir "$l.traineddata") }
  Test-Ocr $bestDir
}

# --- Local model: llama.cpp release + small GGUF from an OCI registry -------
$modelDir = Join-Path $Work 'model'
New-Item -ItemType Directory -Force -Path $modelDir | Out-Null
Step 'llama-server-install' (Join-Path $modelDir 'llama') {
  $zip = Join-Path $modelDir 'llama.zip'
  Invoke-WebRequest $LlamaUrl -OutFile $zip
  Expand-Archive $zip -DestinationPath (Join-Path $modelDir 'llama') -Force
  Remove-Item $zip
  $srv = Get-ChildItem (Join-Path $modelDir 'llama') -Recurse -Filter llama-server.exe | Select-Object -First 1
  Fail-If (-not $srv) 'llama-server.exe not in the archive'
  "llama.cpp $LlamaTag, $($srv.FullName)"
}
Step 'model-download' (Join-Path $modelDir 'model.gguf') {
  $tok = (Invoke-RestMethod "https://auth.docker.io/token?service=registry.docker.io&scope=repository:${ModelRepo}:pull").token
  $h = @{ Authorization = "Bearer $tok" }
  $m = Invoke-RestMethod "https://registry-1.docker.io/v2/$ModelRepo/manifests/$ModelTag" -Headers ($h + @{ Accept = 'application/vnd.oci.image.manifest.v1+json' })
  $digest = ($m.layers | Where-Object { $_.mediaType -like '*gguf.v3' }).digest
  Invoke-WebRequest "https://registry-1.docker.io/v2/$ModelRepo/blobs/$digest" -Headers $h -OutFile (Join-Path $modelDir 'model.gguf')
  $sha = (Get-FileHash (Join-Path $modelDir 'model.gguf') -Algorithm SHA256).Hash.ToLower()
  Fail-If (($sha -ne $ModelSha) -or ($digest -ne "sha256:$ModelSha")) "SHA-256 mismatch: $sha"
  "$ModelRepo`:$ModelTag, SHA-256 verified"
}
Step 'model-load-and-chat' $null {
  $srv = Get-ChildItem (Join-Path $modelDir 'llama') -Recurse -Filter llama-server.exe | Select-Object -First 1
  $p = Start-Process $srv.FullName -ArgumentList '-m', (Join-Path $modelDir 'model.gguf'), '--host', '127.0.0.1', '--port', '18080', '-c', '65536', '--jinja' `
    -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $Work 'logs\llama.out.log') -RedirectStandardError (Join-Path $Work 'logs\llama.err.log')
  try {
    $up = $false
    for ($i = 0; $i -lt 120 -and -not $up; $i++) {
      if ($p.HasExited) { throw "llama-server exited with code $($p.ExitCode)" }
      try { Invoke-RestMethod 'http://127.0.0.1:18080/health' -TimeoutSec 2 | Out-Null; $up = $true } catch { Start-Sleep 1 }
    }
    Fail-If (-not $up) 'llama-server not healthy in 120 s'
    $r = Invoke-RestMethod 'http://127.0.0.1:18080/v1/chat/completions' -Method Post -ContentType 'application/json' `
      -Body '{"messages":[{"role":"user","content":"Say hello in French."}],"max_tokens":24,"temperature":0}'
    "healthy after about $i s; reply: $($r.choices[0].message.content)"
  } finally { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
}

# --- Antivirus: uv.exe -------------------------------------------------------
# Upstream's installer ships uv. Defender has been reported to flag uv.exe as a
# false positive. Install uv from PyPI, run it, then read what Defender logged.
Step 'uv-defender-check' $null {
  $vpy = Join-Path $venv 'Scripts\python.exe'
  & $vpy -m pip install --quiet 'uv==0.8.17'; Fail-If ($LASTEXITCODE -ne 0) 'pip install uv failed'
  $uv = Join-Path $venv 'Scripts\uv.exe'
  $v = & $uv --version
  Start-Sleep 5
  $threats = @()
  try { $threats = @(Get-MpThreatDetection -ErrorAction Stop) } catch { }
  $hits = @($threats | Where-Object { $_.Resources -match 'uv\.exe' })
  "uv.exe runs ($v); Defender detections total=$($threats.Count), mentioning uv.exe=$($hits.Count). Hosted-runner Defender may be configured differently from a consumer PC."
}

$context['tesseractSource'] = $tessSource
$out = [ordered]@{ context = $context; steps = $results }
$out | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $Work 'results.json') -Encoding utf8
Write-Host "results: $(Join-Path $Work 'results.json')"
# A failed step is a finding, not a job failure; the artifact carries it.
exit 0
