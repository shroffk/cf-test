#!../../bin/windows-x64-static/cf-test

#- You may have to change cf-test to something else
#- everywhere it appears in this file

< envPaths

cd "${TOP}"

## Register all support components
dbLoadDatabase "dbd/cf-test.dbd"
cf_test_registerRecordDeviceDriver pdbbase

## Load record instances
#dbLoadRecords("db/cf-test.db","user=shroffk")
dbLoadRecords("C:\git\cf\recsync\client\db/reccaster.db", "P=TST{IOC:cf-test}RecSync")

# load test PV's
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}00")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}01")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}02")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}03")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}04")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}05")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}06")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}07")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}08")
dbLoadRecords("db/test-pvs.db", "P=TST{IOC:cf-test}09")

cd "${TOP}/iocBoot/${IOC}"
iocInit

## Start any sequence programs
#seq sncxxx,"user=shroffk"
