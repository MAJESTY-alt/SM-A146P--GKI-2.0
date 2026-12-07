
#!/usr/bin/env bash

### AnyKernel3 — Galaxy A14 5G (SM-A146P / SM-A146U)
### GKI 2.0 — Android 15 / Kernel 6.6
### Based on osm0sis @ XDA Developers

### AnyKernel setup
properties() { '
kernel.string=GKI-FINASU_KAZESU_SUKISU ROOT
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=a14xm
device.name2=
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
# GKI: boot only contains the kernel.
BLOCK=boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# Import AnyKernel3 functions and variables
. tools/ak3-core.sh;

# ---------------------------------------------------------
# MAJESTY INSTALLER LOGO
# ---------------------------------------------------------

ui_print ""
ui_print "               M   M   "
ui_print "               MM MM   "
ui_print "               M M M   "
ui_print "               M   M   "
ui_print "               M   M   "
ui_print ""
ui_print "         MAJESTY CUSTOM KERNEL"
ui_print "         GALAXY A14 5G - a14xm"
ui_print ""

# ---------------------------------------------------------
# Replace only the kernel, preserving the ramdisk.
# ---------------------------------------------------------

split_boot;
flash_boot;

## end boot install
