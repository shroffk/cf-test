param(
  [int]$Count = 0,
  [string]$Top,
  [ValidateRange(0,600000)]
  [int]$DelayMilliseconds = 500,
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
if (-not $Top) {
  $Top = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
}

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
  $iocName = '{0}{1:D2}' -f $config.ioc_name_prefix, $i
  $exePath = Join-Path $Top "bin/$($config.arch)/$($config.binary_name).exe"
  $iocDir = Join-Path $Top "iocBoot/$iocName"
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
