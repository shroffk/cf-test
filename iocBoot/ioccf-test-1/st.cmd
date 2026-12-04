#!../../bin/windows-x64-static/cf-test-1

#- You may have to change cf-test-1 to something else
#- everywhere it appears in this file

< envPaths

cd "${TOP}"

## Register all support components
dbLoadDatabase "dbd/cf-test.dbd"
cf_test_registerRecordDeviceDriver pdbbase

## Load record instances
dbLoadRecords("C:\git\cf\recsync\client\db/reccaster.db", "P=TST{IOC:cf-test-1}RecSync")

# load test PV's
dbLoadRecords("db/test-pvs-tags.db", "P=TST{IOC:cf-test}00")

cd "${TOP}/iocBoot/${IOC}"
iocInit

## Start any sequence programs
#seq sncxxx,"user=shroffk"
