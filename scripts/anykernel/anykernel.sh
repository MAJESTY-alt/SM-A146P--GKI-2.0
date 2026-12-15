
#!/usr/bin/env bash

### AnyKernel3 — MAJESTY Custom Kernel
### Samsung Galaxy A14 5G (SM-A146P / SM-A146U)
### GKI 2.0 — Android 15 / Kernel 6.6-127
### Based on osm0sis @ XDA Developers

### AnyKernel setup
properties() { '
kernel.string=GKI-FINASU_KAZESU_SUKISU ROOT
do.devicecheck=0
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
do.check_boot_version=0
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

# GKI boot partition configuration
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
ui_print "       __  __  "
ui_print "      |  \\/  |"
ui_print "      | |\\/| |"
ui_print "      | |   | |"
ui_print "      |_|   |_|"
ui_print ""
ui_print "       MAJESTY"
ui_print "    CUSTOM KERNEL"
ui_print "  GALAXY A14 5G - a14xm"
ui_print ""

# ---------------------------------------------------------
# KERNEL INSTALLATION
# ---------------------------------------------------------

ui_print "Splitting boot image..."
split_boot

ui_print "Flashing kernel to boot partition..."
flash_boot

ui_print ""
ui_print "MAJESTY kernel installation completed!"
ui_print ""

## end boot install
