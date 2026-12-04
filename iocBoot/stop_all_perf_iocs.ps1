param(
  [ValidateRange(1,20)]
  [int]$Count = 20,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$stateFile = Join-Path $PSScriptRoot 'perf_ioc_processes.json'
if (-not (Test-Path $stateFile)) {
  Write-Warning "No perf IOC state file found at $stateFile"
  exit 0
}

$loaded = Get-Content $stateFile -Raw | ConvertFrom-Json
$targetNames = 1..$Count | ForEach-Object { 'ioccf-perf-{0:D2}' -f $_ }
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
