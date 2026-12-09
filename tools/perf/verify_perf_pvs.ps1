param(
  [int]$Count = 1,
  [string]$EpicsBase,
  [ValidateRange(1,300)]
  [int]$TimeoutSeconds = 2,
  [string]$CagetPath
)

$ErrorActionPreference = 'Stop'
$manifestFile = Join-Path $PSScriptRoot 'perf-test.json'
if (-not (Test-Path $manifestFile)) {
  throw "No performance-test manifest found at $manifestFile. Run generate_perf_iocs.py first."
}

$config = Get-Content $manifestFile -Raw | ConvertFrom-Json
if ([int]$config.schema_version -ne 1) {
  throw "Unsupported performance-test manifest schema: $($config.schema_version)"
}

$maxCount = [int]$config.num_iocs
if ($Count -lt 1 -or $Count -gt $maxCount) {
  throw "Count must be between 1 and $maxCount."
}
if (-not $EpicsBase) {
  $EpicsBase = [string]$config.epics_base_path
}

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

$iocPrefix = [string]$config.ioc_name_prefix
$samplePvs = @(
  "TST{IOC:$($iocPrefix)01}RecSyncState-Sts"
  "TST{IOC:$($iocPrefix)01}RecSyncMsg-I"
)

function Get-RecordSuffix([int]$Index) {
  $number = '{0:D4}' -f $Index
  switch ($Index % 3) {
    1 { return "AI:$number" }
    2 { return "BI:$number" }
    0 { return "STR:$number" }
  }
}

$initialSampleCount = [Math]::Min(3, [int]$config.pvs_per_load)
for ($index = 1; $index -le $initialSampleCount; $index++) {
  $samplePvs += "TST{IOC:$($iocPrefix)01}L001:$(Get-RecordSuffix $index)"
}

if ($Count -gt 1) {
  $lastIoc = '{0}{1:D2}' -f $iocPrefix, $Count
  $lastLoad = '{0:D3}' -f [int]$config.loads_per_ioc
  $lastRecord = Get-RecordSuffix ([int]$config.pvs_per_load)
  $samplePvs += @(
    "TST{IOC:$lastIoc}RecSyncState-Sts"
    "TST{IOC:$lastIoc}L${lastLoad}:$lastRecord"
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
