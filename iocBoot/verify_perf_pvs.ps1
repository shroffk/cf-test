param(
  [ValidateRange(1,20)]
  [int]$Count = 1,
  [string]$EpicsBase = 'C:/git/epics/epics-base',
  [ValidateRange(1,300)]
  [int]$TimeoutSeconds = 2,
  [string]$CagetPath
)

$ErrorActionPreference = 'Stop'
if (-not $CagetPath) {
  $candidate = Join-Path $EpicsBase 'bin/windows-x64/caget.exe'
  if (Test-Path $candidate) {
    $CagetPath = $candidate
  } else {
    $command = Get-Command caget.exe -ErrorAction SilentlyContinue
    if ($command) {
      $CagetPath = $command.Source
    }
  }
}

if (-not $CagetPath -or -not (Test-Path $CagetPath)) {
  throw 'Unable to find caget.exe. Use -CagetPath or -EpicsBase.'
}

$samplePvs = @(
  'TST{IOC:ioccf-perf-01}RecSyncState-Sts',
  'TST{IOC:ioccf-perf-01}RecSyncMsg-I',
  'TST{IOC:ioccf-perf-01}L001:AI:0001',
  'TST{IOC:ioccf-perf-01}L001:BI:0002',
  'TST{IOC:ioccf-perf-01}L001:STR:0003'
)

if ($Count -gt 1) {
  $lastIoc = ('ioccf-perf-{0:D2}' -f $Count)
  $samplePvs += @(
    "TST{IOC:$lastIoc}RecSyncState-Sts"
    "TST{IOC:$lastIoc}L100:AI:0997"
  )
}

$failed = 0
foreach ($pv in $samplePvs) {
  $output = & $CagetPath -w $TimeoutSeconds -t $pv 2>&1
  $exitCode = $LASTEXITCODE
  if ($exitCode -eq 0) {
    $value = ($output | Out-String).Trim()
    Write-Host "[OK]   $pv => $value"
  } else {
    $message = ($output | Out-String).Trim()
    Write-Host "[FAIL] $pv => $message"
    $failed++
  }
}

if ($failed -gt 0) {
  throw "Verification failed for $failed PV(s)."
}

Write-Host "Verified $($samplePvs.Count) PV(s) successfully."
