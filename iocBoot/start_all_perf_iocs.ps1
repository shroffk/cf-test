param(
  [ValidateRange(1,20)]
  [int]$Count = 20,
  [string]$Top = 'C:/git/epics/IOCs/cf-test',
  [ValidateRange(0,600000)]
  [int]$DelayMilliseconds = 500,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$stateFile = Join-Path $PSScriptRoot 'perf_ioc_processes.json'
$stateEntries = @()
if (Test-Path $stateFile) {
  try {
    $loaded = Get-Content $stateFile -Raw | ConvertFrom-Json
    foreach ($entry in @($loaded)) {
      if (-not $entry) { continue }
      $process = Get-Process -Id $entry.ProcessId -ErrorAction SilentlyContinue
      if ($process) {
        $stateEntries += [pscustomobject]@{
          IocName = $entry.IocName
          ProcessId = $entry.ProcessId
          ProcessStartTimeUtc = $entry.ProcessStartTimeUtc
          WorkingDirectory = $entry.WorkingDirectory
          StartedAtUtc = $entry.StartedAtUtc
          StCmd = $entry.StCmd
        }
      }
    }
  } catch {
    Write-Warning "Ignoring unreadable state file: $stateFile"
  }
}

for ($i = 1; $i -le $Count; $i++) {
  $iocName = ('ioccf-perf-{0:D2}' -f $i)
  $exePath = "$Top/bin/windows-x64-static/cf-test.exe"
  $iocDir = "$Top/iocBoot/$iocName"
  $stCmd = 'st.cmd'
  Write-Host "Starting $iocName"
  if ($DryRun) {
    Write-Host "  DRY RUN: $exePath $iocDir/$stCmd"
    continue
  }

  $process = Start-Process -FilePath $exePath -ArgumentList $stCmd -WorkingDirectory $iocDir -WindowStyle Minimized -PassThru
  $processStartTimeUtc = $null
  try {
    $processStartTimeUtc = $process.StartTime.ToUniversalTime().ToString('o')
  } catch {
  }
  $stateEntries = @($stateEntries | Where-Object { $_.IocName -ne $iocName })
  $stateEntries += [pscustomobject]@{
    IocName = $iocName
    ProcessId = $process.Id
    ProcessStartTimeUtc = $processStartTimeUtc
    WorkingDirectory = $iocDir
    StartedAtUtc = [DateTime]::UtcNow.ToString('o')
    StCmd = $stCmd
  }

  if ($i -lt $Count -and $DelayMilliseconds -gt 0) {
    Start-Sleep -Milliseconds $DelayMilliseconds
  }
}

if (-not $DryRun) {
  $stateEntries | Sort-Object IocName | ConvertTo-Json -Depth 3 | Set-Content $stateFile -Encoding Ascii
}

Write-Host "Launched $Count perf IOC process(es)."
