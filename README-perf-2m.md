# cf-test 2M PV Performance IOC Setup

Generated artifacts:
- `db/perf-test-pvs.db` with passive `ai`/`bi`/`stringin` records
- `iocBoot/ioccf-perf-01` .. `iocBoot/ioccf-perf-20`
- each IOC uses `#!../../bin/windows-x64-static/cf-test`
- each IOC loads the local installed `db/reccaster.db`
- each generated `st.cmd` is self-contained and sets `IOC`, `TOP`, `RECCASTER`, and `EPICS_BASE`

Count math:
- PVs per `perf-test-pvs.db` load: 1000
- loads per IOC: 100
- PVs per IOC: 100000
- IOC count: 20
- total PVs: 2000000

PV naming notes:
- Perf PV prefix pattern per IOC/load: `TST{IOC:ioccf-perf-XX}LYYY:`
- Record name pattern in `perf-test-pvs.db`: `AI:NNNN`, `BI:NNNN`, `STR:NNNN`
- Full PV format examples:
  - `TST{IOC:ioccf-perf-01}L001:AI:0001`
  - `TST{IOC:ioccf-perf-01}L001:BI:0002`
  - `TST{IOC:ioccf-perf-01}L001:STR:0003`
  - `TST{IOC:ioccf-perf-20}L100:AI:0997`

RecCaster PVs (from `db/reccaster.db`):
- `$(P)State-Sts` (mbbi)
- `$(P)Msg-I` (stringin)

In each perf IOC `st.cmd`, RecCaster is loaded with:
- `P=TST{IOC:ioccf-perf-XX}RecSync`

So the concrete RecCaster PV examples are:
- `TST{IOC:ioccf-perf-01}RecSyncState-Sts`
- `TST{IOC:ioccf-perf-01}RecSyncMsg-I`
- `TST{IOC:ioccf-perf-20}RecSyncState-Sts`
- `TST{IOC:ioccf-perf-20}RecSyncMsg-I`

Regenerate files:
```powershell
py -3 iocBoot/generate_perf_iocs.py
```

Start perf IOCs (PowerShell):
```powershell
# Start all 20 (default)
./iocBoot/start_all_perf_iocs.ps1

# Start first N IOCs (N must be 1..20)
./iocBoot/start_all_perf_iocs.ps1 -Count 5

# Stagger startup by 750 ms between IOC launches
./iocBoot/start_all_perf_iocs.ps1 -Count 5 -DelayMilliseconds 750

# Preview commands without launching processes
./iocBoot/start_all_perf_iocs.ps1 -Count 3 -DryRun
```

Stop perf IOCs:
```powershell
# Stop all tracked perf IOCs
./iocBoot/stop_all_perf_iocs.ps1

# Stop first N tracked perf IOCs
./iocBoot/stop_all_perf_iocs.ps1 -Count 5
```

Quick PV verification:
```powershell
# Verify sample PVs for the first IOC
./iocBoot/verify_perf_pvs.ps1 -Count 1

# Verify sample PVs for the first and last running IOC in a set
./iocBoot/verify_perf_pvs.ps1 -Count 5

# Use a longer caget timeout if startup is still settling
./iocBoot/verify_perf_pvs.ps1 -Count 5 -TimeoutSeconds 5
```

If script execution is blocked in the current shell:
```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
./iocBoot/start_all_perf_iocs.ps1 -Count 5
```

Run one IOC manually:
```powershell
./bin/windows-x64-static/cf-test.exe iocBoot/ioccf-perf-01/st.cmd
```

Equivalent manual launch from the IOC boot directory:
```powershell
Set-Location ./iocBoot/ioccf-perf-01
../../bin/windows-x64-static/cf-test.exe st.cmd
```
