# cf-test Performance IOC Setup

The generator creates a configurable performance test and records its dimensions in
`tools/perf/perf-test.json`. The start, stop, and verification tools read that manifest,
so they work with non-default IOC and PV counts without being regenerated.

Generated artifacts:
- `db/perf-test-pvs.db`
- `iocBoot/ioccf-perf-01` through the configured IOC count
- `tools/perf/perf-test.json`

## Count math

The generated test size is calculated as:

```text
PVs per IOC = loads per IOC x PVs per load
Total PVs   = IOC count x PVs per IOC
```

The defaults produce the 2 million PV test:

- PVs per database load: 1,000
- Loads per IOC: 100
- PVs per IOC: 100,000
- IOC count: 20
- Total PVs: 2,000,000

For a custom test, the generated `tools/perf/perf-test.json` records all three inputs
and the calculated `pvs_per_ioc` and `total_pvs` values used by the helper scripts.

## PV naming

Each IOC is named `ioccf-perf-XX`. Performance PVs use this pattern:

```text
TST{IOC:ioccf-perf-XX}LYYY:<record-type>:NNNN
```

- `XX` identifies the IOC, for example `01` or `20`.
- `YYY` identifies the database load, for example `001` or `100`.
- `NNNN` identifies the record within `perf-test-pvs.db`.
- Record types cycle through `AI`, `BI`, and `STR`.

Default-configuration examples:

- `TST{IOC:ioccf-perf-01}L001:AI:0001`
- `TST{IOC:ioccf-perf-01}L001:BI:0002`
- `TST{IOC:ioccf-perf-01}L001:STR:0003`
- `TST{IOC:ioccf-perf-20}L100:AI:0997`

## RecCaster PVs

Each generated IOC loads `db/reccaster.db` with this prefix:

```text
TST{IOC:ioccf-perf-XX}RecSync
```

The resulting status PVs include:

- `TST{IOC:ioccf-perf-01}RecSyncState-Sts`
- `TST{IOC:ioccf-perf-01}RecSyncMsg-I`
- `TST{IOC:ioccf-perf-20}RecSyncState-Sts`
- `TST{IOC:ioccf-perf-20}RecSyncMsg-I`

## Build

cf-test needs a built EPICS base and RecCaster. Override the default paths in
`configure/RELEASE` by creating `configure/RELEASE.local`:

```makefile
RECCASTER=/path/to/reccaster
EPICS_BASE=/path/to/epics-base
```

Then build with `make`. `make clean` and `make distclean` remove `db/`, so generate the
test after building.

## Generate the test

Generate the default 2 million PV test:

```powershell
py -3 tools/perf/generate_perf_iocs.py
```

Generate a smaller test:

```powershell
py -3 tools/perf/generate_perf_iocs.py --num-iocs 3 --loads-per-ioc 10 --pvs-per-load 100
```

On Linux, select the EPICS target architecture and provide Linux installation paths:

```bash
python3 tools/perf/generate_perf_iocs.py \
	--arch linux-x86_64 \
	--top-path "$PWD" \
	--reccaster-path /opt/reccaster \
	--epics-base-path /opt/epics-base
```

The Bash tools require Bash 4 or newer, Python 3, and Linux `/proc`. They are native
Bash implementations and do not require PowerShell.

The commands below assume the default 20-IOC configuration. For a custom test, `-Count`
must not exceed `num_iocs` in `tools/perf/perf-test.json`.

## Start performance IOCs

PowerShell:

```powershell
# Start all configured IOCs
./tools/perf/start_all_perf_iocs.ps1

# Start the first N IOCs
./tools/perf/start_all_perf_iocs.ps1 -Count 5

# Stagger startup by 750 ms between IOC launches
./tools/perf/start_all_perf_iocs.ps1 -Count 5 -DelayMilliseconds 750

# Preview commands without launching processes
./tools/perf/start_all_perf_iocs.ps1 -Count 3 -DryRun
```

Bash:

```bash
# Start all configured IOCs
./tools/perf/start_all_perf_iocs.sh

# Start the first N IOCs
./tools/perf/start_all_perf_iocs.sh --count 5

# Stagger startup by 750 ms between IOC launches
./tools/perf/start_all_perf_iocs.sh --count 5 --delay-ms 750

# Preview commands without launching processes
./tools/perf/start_all_perf_iocs.sh --count 3 --dry-run
```

The start script records process IDs and start times in
`tools/perf/perf_ioc_processes.json` on Windows or
`tools/perf/perf_ioc_processes.linux.json` on Linux. The stop script uses that state to
avoid stopping an unrelated process if the operating system has reused an old process ID.

## Stop performance IOCs

PowerShell:

```powershell
# Stop all configured, tracked performance IOCs
./tools/perf/stop_all_perf_iocs.ps1

# Stop the first N tracked performance IOCs
./tools/perf/stop_all_perf_iocs.ps1 -Count 5

# Preview which tracked processes would be stopped
./tools/perf/stop_all_perf_iocs.ps1 -Count 5 -DryRun
```

Bash:

```bash
# Stop all configured, tracked performance IOCs
./tools/perf/stop_all_perf_iocs.sh

# Stop the first N tracked performance IOCs
./tools/perf/stop_all_perf_iocs.sh --count 5

# Preview which tracked processes would be stopped
./tools/perf/stop_all_perf_iocs.sh --count 5 --dry-run
```

## Verify PVs

PowerShell:

```powershell
# Verify sample PVs for the first IOC
./tools/perf/verify_perf_pvs.ps1 -Count 1

# Verify sample PVs for the first and last IOC in a running set
./tools/perf/verify_perf_pvs.ps1 -Count 5

# Use a longer caget timeout if startup is still settling
./tools/perf/verify_perf_pvs.ps1 -Count 5 -TimeoutSeconds 5
```

Bash:

```bash
# Verify sample PVs for the first IOC
./tools/perf/verify_perf_pvs.sh --count 1

# Verify sample PVs for the first and last IOC in a running set
./tools/perf/verify_perf_pvs.sh --count 5

# Use a longer caget timeout if startup is still settling
./tools/perf/verify_perf_pvs.sh --count 5 --timeout 5
```

The verification script derives its sample PV names from `perf-test.json`, including
the configured last load and record number.

If script execution is blocked in the current shell:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
./tools/perf/start_all_perf_iocs.ps1 -Count 5
```

## Run one IOC manually

Launch directly from the repository root:

```powershell
./bin/windows-x64-static/cf-test.exe iocBoot/ioccf-perf-01/st.cmd
```

Equivalent launch from the IOC boot directory:

```powershell
Set-Location ./iocBoot/ioccf-perf-01
../../bin/windows-x64-static/cf-test.exe st.cmd
```

On Linux:

```bash
cd ./iocBoot/ioccf-perf-01
../../bin/linux-x86_64/cf-test st.cmd
```
