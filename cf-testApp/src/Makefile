TOP=../..

include $(TOP)/configure/CONFIG
#----------------------------------------
#  ADD MACRO DEFINITIONS AFTER THIS LINE
#=============================

#=============================
# Build the IOC application

PROD_IOC = cf-test
# cf-test.dbd will be created and installed
DBD += cf-test.dbd

# cf-test.dbd will be made up from these files:
cf-test_DBD += base.dbd

cf-test_DBD += reccaster.dbd

cf-test_DBD += PVAServerRegister.dbd

cf-test_DBD += qsrv.dbd

# Include dbd files from all support applications:
#cf-test_DBD += xxx.dbd

# Add all the support libraries needed by this IOC
#cf-test_LIBS += xxx

# cf-test_registerRecordDeviceDriver.cpp derives from cf-test.dbd
cf-test_SRCS += cf-test_registerRecordDeviceDriver.cpp

# Build the main IOC entry point on workstation OSs.
cf-test_SRCS_DEFAULT += cf-testMain.cpp
cf-test_SRCS_vxWorks += -nil-

# Add support from base/src/vxWorks if needed
#cf-test_OBJS_vxWorks += $(EPICS_BASE_BIN)/vxComLibrary

# Finally link to the EPICS Base libraries
cf-test_LIBS += $(EPICS_BASE_IOC_LIBS)

cf-test_LIBS += pvAccessIOC
cf-test_LIBS += pvAccess
cf-test_LIBS += pvData
cf-test_LIBS += nt
cf-test_LIBS += reccaster
cf-test_LIBS += qsrv
cf-test_LIBS += $(EPICS_BASE_PVA_CORE_LIBS)
cf-test_LIBS += $(EPICS_BASE_IOC_LIBS)

#===========================

include $(TOP)/configure/RULES
#----------------------------------------
#  ADD RULES AFTER THIS LINE

