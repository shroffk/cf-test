param(
  [int]$Count = 0,
  [switch]$DryRun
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
if ($Count -eq 0) {
  $Count = $maxCount
}
if ($Count -lt 1 -or $Count -gt $maxCount) {
  throw "Count must be between 1 and $maxCount."
}

$stateFile = Join-Path $PSScriptRoot 'perf_ioc_processes.json'
if (-not (Test-Path $stateFile)) {
  Write-Warning "No perf IOC state file found at $stateFile"
  exit 0
}

$loaded = Get-Content $stateFile -Raw | ConvertFrom-Json
$targetNames = 1..$Count | ForEach-Object { '{0}{1:D2}' -f $config.ioc_name_prefix, $_ }
$remaining = @()
$stopped = 0
$skipped = 0

foreach ($entry in @($loaded)) {
  if (-not $entry) { continue }
  $process = Get-Process -Id $entry.ProcessId -ErrorAction SilentlyContinue
  $keepEntry = $false

  if ($process) {
    $matchesStartTime = $true
    if ($entry.ProcessStartTimeUtc) {
      try {
        $matchesStartTime = ($process.StartTime.ToUniversalTime().ToString('o') -eq $entry.ProcessStartTimeUtc)
      } catch {
        $matchesStartTime = $false
      }
    }

    if (-not $matchesStartTime) {
      Write-Warning "Skipping $($entry.IocName): PID $($entry.ProcessId) was reused by another process"
      $skipped++
      continue
    }

    if ($targetNames -contains $entry.IocName) {
      Write-Host "Stopping $($entry.IocName) (PID $($entry.ProcessId))"
      if (-not $DryRun) {
        Stop-Process -Id $entry.ProcessId -Force
      }
      $stopped++
    } else {
      $keepEntry = $true
    }
  } elseif (-not ($targetNames -contains $entry.IocName)) {
    $keepEntry = $true
  } else {
    Write-Host "Skipping $($entry.IocName): process is not running"
    $skipped++
  }

  if ($keepEntry) {
    $remaining += [pscustomobject]@{
      IocName = $entry.IocName
      ProcessId = $entry.ProcessId
      ProcessStartTimeUtc = $entry.ProcessStartTimeUtc
      WorkingDirectory = $entry.WorkingDirectory
      StartedAtUtc = $entry.StartedAtUtc
      StCmd = $entry.StCmd
    }
  }
}

if (-not $DryRun) {
  if ($remaining.Count -gt 0) {
    $remaining | Sort-Object IocName | ConvertTo-Json -Depth 3 | Set-Content $stateFile -Encoding Ascii
  } else {
    Remove-Item $stateFile -Force -ErrorAction SilentlyContinue
  }
}

Write-Host "Stopped $stopped perf IOC process(es); skipped $skipped."
