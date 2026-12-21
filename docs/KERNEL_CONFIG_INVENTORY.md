# MAJESTY Kernel Configuration Inventory

Audit target: branch `SUSFS-TEST-ALL`
Repository: `MAJESTY-alt/SM-A146P--GKI-2.0`
Audit method: static inspection of the repository's kernel configuration inputs,
build entrypoints, Kconfig declarations, and checked-in configuration snapshots.
A configuration-only `.config` was generated and validated for `none`; no kernel
objects were compiled.

## Reading this inventory

The values below are values explicitly declared in a source defconfig or
fragment. They are **not a promise that `olddefconfig` preserves the value**:
Kconfig dependencies, unavailable symbols, and selected build mode can change
the resolved `.config`. `y`, `m`, and `n` are the declared tristate values;
`m` means a loadable module. Numeric and quoted values are shown literally.
“Build-controlled” means the source or its application depends on the selected
build entrypoint, manager flavor, profile, or environment. “Hardcoded” means
the value is written directly in a source file that the described path applies.

The repository has two distinct build paths. The GitHub workflow invokes
`scripts/build_ksu.sh`; the top-level `build_kernel.sh` invokes the MediaTek
device-modules/Kleaf build. Do not combine their fragment sequences when
reasoning about an output.

## Build paths and order

| Path | Configuration input order | Build-time controls and notes |
|---|---|---|
| `.github/workflows/build-kernel.yml` → `scripts/build_ksu.sh` | `kernel-6.6/arch/arm64/configs/gki_defconfig` → `kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig` → `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` → `S96901AA1.config` → `S96901AA1_debug.config` → exactly one selected root fragment (except `none`) → `mountify.config` → `susfs.config` when supported/enabled → optional performance/feature fragments → `scripts/configs/samsung-security.config` → generated root-aware DEFEX fragment; then `make olddefconfig`. | `KCONFIG_EXT_PREFIX` points Kconfig at the device-module tree. `KSU` selects `next`, `finasu`, `sukisu`, `kazesu`, `bakasu`, or `none`. Workflow `all` expands into separate manager matrix entries; `none` remains a separate selection. |
| Top-level `build_kernel.sh` → device-modules `build.sh` | The generated build config uses GKI as the initial configuration, then merges `mediatek-bazel_defconfig` → `mt6833_overlay.config` → `S96901AA1.config` → `S96901AA1_debug.config` → `kernel/configs/sign.config`; `olddefconfig` resolves the result. The selected mode is `user`, so the generator does not append `eng.config` or `userdebug.config`. | The script sets `PROJECT=mgk_64_k66`, `MODE=user`, and the same three overlay names. It does not apply the root-manager, Mountify, SUSFS, or performance fragments from `scripts/configs/`. The MGK build config can additionally source `GKI_DEFCONFIG_FRAGMENT` if that environment variable is nonempty; the top-level script does not set it. |

`scripts/build_ksu.sh` creates a fresh `out/obj/.config` by calling
`kernel-6.6/scripts/kconfig/merge_config.sh -m -O ...` on its fragment list,
then runs `make olddefconfig`. It verifies selected settings and copies that
resolved file to `out/dist/kernel.config`. The device-modules path is generated
by `kernel/kernel_device_modules-6.6/scripts/gen_build_config.py`; it applies
the selected project defconfig and overlays in its `PRE_DEFCONFIG_CMDS`,
followed by `olddefconfig`. Its generated config also uses
`build.config.mtk.aarch64.mgk`.

The `-m` merge mode uses later explicit fragment assignments as the winner for
duplicate symbols. This describes the merge inputs only; Kconfig may still
change or drop requested values during `olddefconfig`.

## Defconfigs and checked-in `.config`

| File | Declared status / role | Build control |
|---|---|---|
| `kernel-6.6/arch/arm64/configs/gki_defconfig` | Android arm64 GKI baseline; used by both audited build paths. | Hardcoded as the base in both generator/build scripts. |
| `kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig` | MediaTek device-modules project defconfig; active in both paths. | Hardcoded as project defconfig in both top-level build scripts. |
| `kernel/kernel_device_modules-6.6/arch/arm64/configs/a14xm_defconfig` | A 9,728-line generated configuration file identifying itself as Linux/arm64 6.6.89. It declares many values but is not selected by either audited repository build entrypoint. | Not applied by the inspected scripts/workflow; could be used by a separate direct make invocation. |
| `kernel/kernel_device_modules-6.6/arch/arm64/configs/a14xm_00_defconfig` | Three-line additional defconfig file; also not selected by the inspected entrypoints. | Not applied by the inspected scripts/workflow. |
| `kernel/kernel_device_modules-6.6/.config` | A checked-in 1,011-line configuration snapshot. It is not the build output path used by either audited entrypoint, and its generation inputs/build identity are not embedded in the file. | Not applied as an input by the inspected scripts. Do not treat it as the effective output of a current build. |

The checked-in `.config` records values such as `CONFIG_ZRAM=m`,
`CONFIG_ZSMALLOC=m`, and `CONFIG_ZRAM_WRITEBACK=y`, but that snapshot does not
establish what the current build scripts would produce.

## Main GKI baseline: selected configuration areas

These are explicit declarations in the active GKI baseline. Only values
relevant to the requested audit areas are listed here; the defconfig also
contains the broader GKI driver and platform selection.

| Configuration option | Current declared value | Description | Source file | State | Control |
|---|---:|---|---|---|---|
| `CONFIG_PREEMPT` | `y` | Enables kernel preemption. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_NO_HZ` | `y` | Enables tickless idle behavior. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_PSI` | `y` | Enables Pressure Stall Information. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_UCLAMP_TASK` | `y` | Enables task utilization clamping. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_UCLAMP_TASK_GROUP` | `y` | Enables utilization clamping on task groups. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_SCHEDSTATS` | `y` | Enables scheduler statistics. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_CPU_FREQ` | `y` | Enables CPU frequency scaling support. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_CPU_FREQ_GOV_SCHEDUTIL` | Not explicitly assigned | Schedutil is supplied by the optional performance fragment, not by the inspected GKI baseline. | `scripts/configs/performance.config` (conditional) | Not determined from this source alone | Build-controlled |
| `CONFIG_BPF_SYSCALL` | `y` | Enables the `bpf()` system call. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_BPF_JIT` | `y` | Enables the BPF just-in-time compiler. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_BPF_JIT_ALWAYS_ON` | `y` | Requires JIT for BPF programs. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_BPF_LSM` | `y` | Enables BPF LSM integration. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_TCP_CONG_ADVANCED` | `y` | Enables advanced TCP congestion-control selection. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_TCP_CONG_BBR` | `y` | Builds the BBR TCP congestion-control algorithm. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_NETFILTER` | `y` | Enables the netfilter framework; the GKI defconfig also enables a number of xtables targets and matches. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_ZRAM` | `m` | Builds compressed RAM block-device support as a module. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Modular | Hardcoded baseline; repeated in device fragments |
| `CONFIG_EXT4_FS` | `y` | Builds the ext4 filesystem. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_EXT4_FS_POSIX_ACL` | `y` | Enables POSIX ACL support for ext4. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_F2FS_FS` | `y` | Builds F2FS. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_F2FS_FS_SECURITY` | `y` | Enables security labels for F2FS. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_F2FS_FS_COMPRESSION` | `y` | Enables F2FS compression support. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_OVERLAY_FS` | `y` | Builds OverlayFS. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline; also required by Mountify fragment |
| `CONFIG_TMPFS` | `y` | Builds tmpfs. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_EROFS_FS` | `y` | Builds EROFS. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_SECURITY` | `y` | Enables the kernel security framework. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_SECURITY_SELINUX` | `y` | Enables SELinux. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_SECURITYFS` | `y` | Enables securityfs. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_HARDENED_USERCOPY` | `y` | Enables hardened usercopy checks. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_FORTIFY_SOURCE` | `y` | Enables compiler-assisted fortified kernel operations. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_KASAN` | `y` | Enables Kernel Address Sanitizer instrumentation. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline; resolved impact depends on build/toolchain |
| `CONFIG_KASAN_HW_TAGS` | `y` | Selects hardware-tag-based KASAN support. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_KPROBES` | `y` | Enables kernel probes; also required by the built-in manager fragments. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_MODVERSIONS` | `y` | Enables module version information. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_MODULE_SIG` | `y` | Enables module-signature support. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline |
| `CONFIG_MODULE_SIG_PROTECT` | `y` | Enables GKI module-signature protection. | `kernel-6.6/arch/arm64/configs/gki_defconfig` | Enabled | Hardcoded baseline; userdebug/eng overlays may unset it |
| `CONFIG_MODULE_SIG_KEY` | `"$(DEVICE_MODULES_REL_DIR)/certs/mtk_signing_key.pem"` | Selects the MediaTek module signing key path. | `kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig` | Non-boolean string | Hardcoded path expression; evaluated in build environment |
| `CONFIG_MODULE_SIG_ALL` | `n` | Does not request signing all modules through this setting. | `kernel/kernel_device_modules-6.6/kernel/configs/sign.config` | Disabled | Device-modules path only |
| `CONFIG_SCHEDSTATS` | `y` | Exposes scheduler statistics; also appears in performance profile. | GKI baseline and `scripts/configs/performance.config` | Enabled declaration; repeated | Hardcoded baseline and optional duplicate |

The baseline GKI defconfig also explicitly sets
`CONFIG_TCP_CONG_BBR=y`, a collection of IPv6 route and mobility features, and
multiple `CONFIG_NETFILTER_XT_*` options to `y`. The complete netfilter and
IPv6 declarations remain in the cited GKI source; this summary does not imply
that options not listed here are disabled.

## MediaTek / MT6833 device configuration

The following are selected MT6833/device declarations and notable
platform-specific settings in `mediatek-bazel_defconfig` and the overlay.
Their final values are subject to the overlay conflict list below and
`olddefconfig`.

| Configuration option | Declared value | Description | Source file | State | Control |
|---|---:|---|---|---|---|
| `CONFIG_ARCH_MEDIATEK` | `y` | Selects the MediaTek architecture/platform configuration. | `kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig` | Enabled | Hardcoded |
| `CONFIG_MTK_PLAT_POWER_6833` | `y` | Selects MT6833 platform power support. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Enabled | Hardcoded overlay |
| `CONFIG_MTK_COMBO_CHIP_CONSYS_6833` | `y` | Selects the MT6833 connectivity subsystem variant. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Enabled | Hardcoded overlay |
| `CONFIG_MTK_CPUHOTPLUG` | `m` | Builds MediaTek CPU hotplug support as a module. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded overlay |
| `CONFIG_MTK_CONN_LTE_IDC_SUPPORT` | `y` | Enables MediaTek LTE inter-device-coexistence support; overlay changes the base `n` to `y`. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Enabled | Hardcoded override |
| `CONFIG_MTK_PPM_V3` | `m` | Builds MediaTek PPM v3 support as a module. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded overlay |
| `CONFIG_MTK_LPM_MT6833` | `m` | Builds MT6833 low-power-management support as a module. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded overlay |
| `CONFIG_MTK_LPM_GS_DUMP_SUPPORT` | `y` | Enables MTK low-power golden-setting dump support. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Enabled | Hardcoded override |
| `CONFIG_MTK_QOS_MT6833` | `y` | Enables MT6833 QoS support. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Enabled | Hardcoded |
| `CONFIG_MTK_GPU_LEGACY` | `y` | Enables the legacy MediaTek GPU configuration. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Enabled | Hardcoded |
| `CONFIG_MTK_GPU_MT6833_SUPPORT` | `m` | Builds MT6833 GPU support as a module. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded |
| `CONFIG_MTK_EMI_LEGACY` | `m` | Builds legacy MediaTek EMI support as a module. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded |
| `CONFIG_MTK_EMI_LEGACY_VERSION` | `2` | Numeric version selector for legacy EMI support. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Non-boolean | Hardcoded |
| `CONFIG_COMMON_CLK_MT6833` | `m` | Builds the MT6833 common clock controller. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded |
| `CONFIG_MTK_CAMERA_RSC_ISP6S` | `m` | Builds the MTK camera RSC ISP6S component. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded |
| `CONFIG_MTK_LEGACY_THERMAL` | `m` | Builds legacy MediaTek thermal support. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Modular | Hardcoded |
| `CONFIG_ZSMALLOC` | `m` | Builds zsmalloc as a module. | `kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig` and `S96901AA1.config` | Modular | Repeated hardcoded declaration |
| `CONFIG_ZRAM` | `m` | Builds zram as a module; the device overlay repeats the baseline. | GKI, MediaTek defconfig, and `S96901AA1.config` | Modular | Repeated hardcoded declaration |
| `CONFIG_ZRAM_WRITEBACK` | `y` | Enables zram writeback support. | `kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig` | Enabled | Hardcoded |
| `CONFIG_MTK_VOW_MAX_PDK_NUMBER` | `1` | Numeric MediaTek voice-wakeup PDK limit; changes base value `2` to `1`. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Non-boolean | Hardcoded override |
| `CONFIG_TEEGRIS_TEE_SUPPORT` | `y` | Enables TEEgris; the MT6833 overlay changes the base module value `m` to `y`. | `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` | Enabled | Hardcoded override |

The full MT6833 overlay also explicitly disables a set of non-target platform
variants and features, including MTK SWPM variants, SLBC features, selected
thermal components, other SoC clock/pinctrl options, and selected audio/video
support. All differing repeated assignments are enumerated in
[Overrides and duplicate declarations](#overrides-and-duplicate-declarations).

## S96901AA1 device fragments

`S96901AA1.config` and `S96901AA1_debug.config` both appear in the applied
sequence. Their setting lists are substantially duplicated. The regular file
has four additional input-booster assignments; the debug file does not unset
them, so its later position alone does not turn them off.

| Configuration option | Declared value | Description | Source file | State | Control |
|---|---:|---|---|---|---|
| `CONFIG_TP_SEC_CMD` | `m` | Builds the device secure touch command component. | `kernel/kernel_device_modules-6.6/kernel/configs/S96901AA1.config` | Modular | Hardcoded |
| `CONFIG_SND_SOC_FS1815N` | `m` | Builds the FS1815N audio component. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_FTS_FT8722` | `m` | Builds the FocalTech FT8722 touchscreen component. | Same | Modular | Hardcoded |
| `CONFIG_TP_NOTIFY` | `m` | Builds the touch-panel notification component. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_ILI7807S` | `m` | Builds the ILI7807S touchscreen component. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_HIMAX_CHIPSET` | `m` | Builds the Himax chipset support. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_HIMAX_COMMON` | `m` | Builds common Himax touchscreen support. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_HIMAX_INCELL` | `m` | Builds Himax in-cell support. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_HIMAX_INSPECT` | `m` | Builds Himax inspection support. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_HIMAX_IC_HX83112` | `m` | Builds the Himax HX83112 IC driver. | Same | Modular | Hardcoded |
| `CONFIG_TOUCHSCREEN_HIMAX_DEBUG` | `y` | Enables Himax touchscreen debug support. | Same | Enabled | Hardcoded |
| `CONFIG_TOUCHSCREEN_HIMAX_EMBEDDED_FIRMWARE` | `m` | Builds Himax embedded-firmware support. | Same | Modular | Hardcoded |
| `CONFIG_SENSORS` | `m` | Builds the sensors subsystem as a module. | Same | Modular | Hardcoded |
| `CONFIG_TYHX_HX9035` | `m` | Builds TYHX HX9035 sensor support. | Same | Modular | Hardcoded |
| `CONFIG_INPUT_A96T376` | `m` | Builds A96T376 input support. | Same | Modular | Hardcoded |
| `CONFIG_SX9375_SAR` | `m` | Builds SX9375 SAR sensor support. | Same | Modular | Hardcoded |
| `CONFIG_DRM_PANEL_WT_TXD_FT8722_CPHY_VDO_90HZ` | `m` | Builds the listed WT/TXD FT8722 90 Hz display panel. | Same | Modular | Hardcoded |
| `CONFIG_DRM_PANEL_WT_TIANMA_ILI7807S_CPHY_VDO_90HZ` | `m` | Builds the listed WT/Tianma ILI7807S 90 Hz display panel. | Same | Modular | Hardcoded |
| `CONFIG_DRM_PANEL_WT_DSBJ_HX83112F_CPHY_VDO_90HZ` | `m` | Builds the listed WT/DSBJ HX83112F 90 Hz display panel. | Same | Modular | Hardcoded |
| `CONFIG_DRM_PANEL_WT_DJN_HX83112F_CPHY_VDO_90HZ` | `m` | Builds the listed WT/DJN HX83112F 90 Hz display panel. | Same | Modular | Hardcoded |
| `CONFIG_DRM_PANEL_WT_CHUANGWEI_ILI7807S_CPHY_VDO_90HZ` | `m` | Builds the listed WT/Chuangwei ILI7807S 90 Hz display panel. | Same | Modular | Hardcoded |
| `CONFIG_DRM_PANEL_VIRTUAL_DSI_VDO_DEFAULT` | `m` | Builds the virtual DSI default panel component. | Same | Modular | Hardcoded |
| `CONFIG_LCM_CUST_COMMON` | `m` | Builds common custom LCM support. | Same | Modular | Hardcoded |
| `CONFIG_HARDEWARE_INFO` | `m` | Builds the hardware information component (symbol spelling as declared). | Same | Modular | Hardcoded |
| `CONFIG_WT_SERIAL_NUM` | `m` | Builds WT serial-number support. | Same | Modular | Hardcoded |
| `CONFIG_SD_DET_ACTIVE_HIGH` | `y` | Selects active-high SD detect behavior. | Same | Enabled | Hardcoded |
| `CONFIG_WING_CAM_CAL` | `y` | Enables WING camera calibration support. | Same | Enabled | Hardcoded |
| `CONFIG_CAM_SC1300CS_LEAK` | `y` | Enables the SC1300CS camera leak option. | Same | Enabled | Hardcoded |
| `CONFIG_W2_CHARGER_PRIVATE` | `y` | Enables W2 private charger support. | Same | Enabled | Hardcoded |
| `CONFIG_WT_PROJECT_S96901AA1` | `y` | Selects the WT S96901AA1 project. | Same | Enabled | Hardcoded |
| `CONFIG_MTK_FLASHLIGHT_PT` | `n` | Disables the MTK flashlight PT option. | Same and `S96901AA1_debug.config` | Disabled | Hardcoded override |
| `CONFIG_MTK_FLASHLIGHT_PT_STRICT` | `n` | Disables strict MTK flashlight PT. | Same and debug file | Disabled | Hardcoded override |
| `CONFIG_MTK_FLASHLIGHT_DLPT` | `n` | Disables MTK flashlight DLPT. | Same and debug file | Disabled | Hardcoded override |
| `CONFIG_WT_HP_MISDETECTION` | `m` | Builds the WT HP misdetection component. | Same | Modular | Hardcoded |
| `CONFIG_WT_EM` | `m` | Builds WT device-type support. | Same | Modular | Hardcoded |
| `CONFIG_WT_RP_VALUE` | `m` | Builds RP value support. | Same | Modular | Hardcoded |
| `CONFIG_WT_SECURITY_MODULE` | `m` | Builds the WT security module. | Same | Modular | Hardcoded |
| `CONFIG_WT_SECUREBOOT_FUSE` | `m` | Builds secure-boot fuse support. | Same | Modular | Hardcoded |
| `CONFIG_MTK_FINGERPRINT_SUPPORT` | `y` | Enables MediaTek fingerprint support. | Same | Enabled | Hardcoded |
| `CONFIG_CHIPONE_FINGERPRINT_W2` | `m` | Builds Chipone W2 fingerprint support. | Same | Modular | Hardcoded |
| `CONFIG_FPC1020_SUPPORT` | `m` | Builds FPC1020 fingerprint support. | Same | Modular | Hardcoded |
| `CONFIG_SILEAD_FINGERPRINT` | `m` | Builds Silead fingerprint support. | Same | Modular | Hardcoded |
| `CONFIG_SEC_INPUT_BOOSTER` | `m` | Builds Samsung input booster support. | `S96901AA1.config` only | Modular | Hardcoded; absent, not unset, in debug fragment |
| `CONFIG_SEC_INPUT_BOOSTER_MTK` | `y` | Selects the MediaTek input-booster backend. | `S96901AA1.config` only | Enabled | Hardcoded; absent, not unset, in debug fragment |
| `CONFIG_SEC_INPUT_BOOSTER_HANDLER` | `y` | Enables the input-booster handler. | `S96901AA1.config` only | Enabled | Hardcoded; absent, not unset, in debug fragment |
| `CONFIG_SEC_INPUT_BOOSTER_MODE` | `y` | Enables the input-booster mode option. | `S96901AA1.config` only | Enabled | Hardcoded; absent, not unset, in debug fragment |

The two files differ in line endings/comments as well as the four input-booster
settings above. The later debug file repeats the shared device settings but
does not declare debug-specific `CONFIG_DEBUG_*` switches.

## Filesystems, memory, networking, scheduler, and security

The GKI baseline table above covers the major filesystem, BPF/networking,
scheduler, memory-compression, and generic hardening settings. These additional
declared settings are relevant to the device overlay and manager builds.

| Configuration option | Declared value | Description | Source file | State | Control |
|---|---:|---|---|---|---|
| `CONFIG_TMPFS_XATTR` | `y` | Enables extended attributes for tmpfs. | `scripts/configs/mountify.config` | Enabled | Added by all `build_ksu.sh` flavors |
| `CONFIG_TMPFS_POSIX_ACL` | `y` | Enables POSIX ACLs for tmpfs. | `scripts/configs/mountify.config` | Enabled | Added by all `build_ksu.sh` flavors |
| `CONFIG_CPU_FREQ_GOV_PERFORMANCE` | `y` | Builds the performance CPU-frequency governor. | `scripts/configs/performance.config` | Enabled when fragment is applied | Profile-controlled |
| `CONFIG_CPU_FREQ_GOV_SCHEDUTIL` | `y` | Builds the schedutil governor. | `scripts/configs/performance.config` | Enabled when fragment is applied | Profile-controlled |
| `CONFIG_SCHEDSTATS` | `y` | Scheduler statistics. | GKI and `scripts/configs/performance.config` | Enabled declaration; repeated | Baseline plus optional profile |
| `CONFIG_MTK_MDPM` | `m` in base; `n` in MT6833 overlay | MediaTek MDPM support. | `mediatek-bazel_defconfig` → `mt6833_overlay.config` | Explicitly disabled by later overlay | Hardcoded override |
| `CONFIG_MTK_MMINFRA` | `m` in base; repeated `n` in overlay | MediaTek MMinfra support. | `mediatek-bazel_defconfig` → `mt6833_overlay.config` | Explicitly disabled by later overlay | Hardcoded override |
| `CONFIG_MTK_MML` | `m` in base; `n` in MT6833 overlay | MediaTek MML support. | `mediatek-bazel_defconfig` → `mt6833_overlay.config` | Explicitly disabled by later overlay | Hardcoded override |
| `CONFIG_MTK_SCHED_FAST_LOAD_TRACKING` | `y` in base; `n` in MT6833 overlay | MediaTek scheduler fast load tracking. | `mediatek-bazel_defconfig` → `mt6833_overlay.config` | Explicitly disabled by later overlay | Hardcoded override |
| `CONFIG_SECURITY_DEFEX` | `y` in base; root-aware final fragment selects `n` for root managers and `y` for `none` | Samsung DEFEX LSM; its Kconfig documents the module as anti-tampering/DEFEX support. | `mediatek-bazel_defconfig` → final generated Samsung security fragment | Final `.config` is checked after `olddefconfig` | Build-controlled |
| `CONFIG_SECURITY_DEFEX_USER` | `y` in base; root-aware final fragment selects `n` for root managers and `y` for `none` | DEFEX user-build selector; depends on `SECURITY_DEFEX`. | Same | Final `.config` is checked after `olddefconfig` | Build-controlled |
| `CONFIG_SECURITY_DSMS` | `y` in base | DSMS support; Kconfig help is generic. Its Kconfig file is not sourced by active `security/Kconfig`, so `olddefconfig` removes the assignment. | `mediatek-bazel_defconfig`; `security/samsung/dsms/Kconfig` is not wired into the active Kconfig | `undef` after `olddefconfig` | Existing Kconfig integration gap; not changed |
| `CONFIG_SECURITY_KUMIHO` | `y` in base | Kumiho support; Kconfig help is generic. Its Kconfig file is not sourced by active `security/Kconfig`, so `olddefconfig` removes the assignment. | `mediatek-bazel_defconfig`; `security/samsung/kumiho/Kconfig` is not wired into the active Kconfig | `undef` after `olddefconfig` | Existing Kconfig integration gap; not changed |
| `CONFIG_FIVE`, `CONFIG_PROCA` | `n` in the MTK base fragment | FIVE is file-based task integrity verification; PROCA is a process authenticator requiring FIVE. Their Kconfig files are not sourced by active `security/Kconfig`. | `mediatek-bazel_defconfig`; Samsung FIVE/PROCA Kconfig files | `undef` after `olddefconfig` | Not enabled or disabled by the new fragment |
| `CONFIG_WT_SECURITY_MODULE` | `m` | WT security module, described by its Kconfig as a WT security module. | Device-module `drivers/wt_security/Kconfig`; MTK/device fragments | `m` in the generated `none` configuration | Preserved by `KCONFIG_EXT_PREFIX` and shared device fragment |
| `CONFIG_WT_SECUREBOOT_FUSE` | `m` | WT secure-boot status interface; Kconfig describes `/proc/secboot_fuse_reg`. | Same | `m` in the generated `none` configuration | Preserved by `KCONFIG_EXT_PREFIX` and shared device fragment |
| `RKP`, `CFP`, `KDP`, `KNOX_NCM` | No Kconfig definitions in the inspected trees | No option can be configured from this source. PROCA/GAF only contains compile-time guards for `RKP_NS_PROT` and `KDP_NS`; these also have no Kconfig definitions here. | `kernel-6.6` and device-module Kconfig/source | `undef` in the generated `none` configuration | Not added to any fragment |
| `CONFIG_MTK_DISABLE_TEMP_PROTECT` | `n` | Disables the named MTK temperature-protection option. | `S96901AA1.config` and debug overlay | Disabled declaration | Hardcoded; repeated |

## Performance profiles

The workflow exposes `balanced`, `performance`, and `none`.

| Workflow selection | Fragment applied | Declared changes | Inventory interpretation |
|---|---|---|---|
| `balanced` (workflow default) | None | No balanced-specific fragment exists in `scripts/configs/`. | Uses the base GKI/device/manager settings. This is a label, not a separate set of values. |
| `performance` | `scripts/configs/performance.config` appended after root and SUSFS fragments | `CPU_FREQ=y`, `CPU_FREQ_GOV_SCHEDUTIL=y`, `CPU_FREQ_GOV_PERFORMANCE=y`, `PSI=y`, `UCLAMP_TASK=y`, `UCLAMP_TASK_GROUP=y`, `SCHEDSTATS=y`. | These are literal declarations in the optional fragment. The script prints their resolved states but does not fail based on that print loop; `olddefconfig` may affect them. |
| `none` | None | No profile fragment. | Also uses the base GKI/device/manager settings. |

`build_kernel.sh` does not set `EXTRA_CONFIG` and does not apply
`performance.config`.

## KernelSU and root-manager options

Manager-specific Kconfig definitions and source are not checked into the
repository. `scripts/build_ksu.sh` fetches the selected manager tree, attaches
its Kconfig/build files to the kernel tree for the build, and configures it
through the corresponding fragment. Therefore these rows describe the
repository's requested values; Kconfig availability and resolved states depend
on the externally selected manager revision.

| Manager selection | Fragment / declared values | SUSFS application | Important qualification |
|---|---|---|---|
| KernelSU-Next (`next`, script default) | `ksu.config`: `KSU=y`, `KPROBES=y`, `KPROBE_EVENTS=y`, `EXT4_FS=y`; `KSU_DEBUG` unset. | Adds common SUSFS settings when enabled. | Workflow `ksun` maps to `next`; common Samsung fragment is applied last. |
| FinaSU (`finasu`) | `finasu.config`: `KSU=y`, `KPROBES=y`, `KPROBE_EVENTS=y`, `KALLSYMS_ALL=y`, `EXT4_FS=y`, `HEADERS_INSTALL=y`. | Adds common SUSFS settings when enabled. | Manager source is fetched externally; exact revision can vary unless pinned. |
| SukiSU-Nova (`sukisu`) | `sukisu.config`: `KSU=y`, `KPROBES=y`, `EXT4_FS=y`. | Adds common SUSFS settings when enabled; SukiSU-specific inline-hook requirement is validated. | SUSFS integration is manager-specific. |
| KazeSU (`kazesu`) | `kazesu.configs`: `KSU=y`, `KPM=y`, `KPROBES=y`, `KPROBE_EVENTS=y`, `KALLSYMS=y`, `KALLSYMS_ALL=y`, `EXT4_FS=y`, `MODULES=y`, `MODULE_UNLOAD=y`. | Script explicitly skips SUSFS for KazeSU. | External manager source and `KPM` Kconfig resolution are build-dependent. |
| BakaSU (`bakasu`) | `bakasu.config`: `KSU=y`, `KSU_SUSFS=y`, `KALLSYMS_ALL=y`, `KPROBES=y`, `EXT4_FS=y`, `KSU_TRACEPOINT_HOOK` unset. | SUSFS is mandatory for this integration; selecting it off is rejected. | Root-specific BakaSU options remain in its own fragment. |
| No manager (`none`) | No manager fragment is appended. | KSU/SUSFS remain absent; shared security config keeps DEFEX enabled. | The generated root-aware fragment explicitly preserves platform DEFEX settings. |
| LKM host fragment | `lkm-host.config`: `MODULES=y`, `MODULE_UNLOAD=y`, `KPROBES=y`, `HAVE_KPROBES=y`, `KPROBE_EVENTS=y`, `EXT4_FS=y`, `KALLSYMS=y`, `KALLSYMS_ALL=y`; module signature force and Samsung DEFEX settings unset. | Not selected by `scripts/build_ksu.sh`. | This is an available fragment, not part of the current build sequence. |

`SUSFS` configuration fragment values:

| Configuration option | Value | Description | Source | State | Control |
|---|---:|---|---|---|---|
| `CONFIG_KSU_SUSFS` | `y` | Enables KernelSU SUSFS integration. | `scripts/configs/susfs.config` | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_SUS_PATH` | `y` | Enables SUSFS path handling. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_SUS_MOUNT` | `y` | Enables SUSFS mount handling. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_SUS_KSTAT` | `y` | Enables SUSFS kstat handling. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_SPOOF_UNAME` | `y` | Enables uname spoofing support. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_ENABLE_LOG` | `y` | Enables SUSFS logging. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS` | `y` | Enables hiding the named symbols. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG` | `y` | Enables command-line/bootconfig spoofing support. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_OPEN_REDIRECT` | `y` | Enables open redirect support. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_SUS_MAP` | `y` | Enables SUS map support. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER` | `y` | Enables priority UID filtering. | Same | Enabled if fragment applies | Build-controlled |
| `CONFIG_KSU_SUSFS_INLINE_HOOK` | `y` for SukiSU only | Enables SukiSU inline-hook integration. | `scripts/configs/sukisu.config` | Enabled only for SukiSU fragment | Build-controlled |

`scripts/susfs/prepare_susfs.sh` describes a pinned SUSFS v2.4.0 source
revision and checks manager-specific Kconfig/source hooks before applying the
SUSFS kernel patch. The source and patch are fetched into `out/`; they are not
checked-in kernel configuration files. The exact final values still depend on
the selected manager's fetched Kconfig and `olddefconfig`.

## Other configuration and build files affecting these paths

| File | Relevance |
|---|---|
| `build_kernel.sh` | Selects `mediatek-bazel_defconfig`, the MT6833/S969 overlays, and `MODE=user`; generates and exports the device-modules build config. |
| `.github/workflows/build-kernel.yml` | Selects root manager and performance profile; sets `EXTRA_CONFIG` and invokes `scripts/build_ksu.sh`. |
| `scripts/build_ksu.sh` | Builds ordered fragment list, runs `merge_config.sh` and `olddefconfig`, verifies selected flags, and exports `kernel.config`. |
| `scripts/check_kernel_config.sh` | Checks manager-specific required options and the shared OverlayFS/tmpfs requirements after config generation. |
| `scripts/susfs/prepare_susfs.sh` | Fetches/checks selected SUSFS integration and applies source patches; does not itself merge `.config`. |
| `kernel/kernel_device_modules-6.6/scripts/gen_build_config.py` | Generates device-modules `build.config` and its `PRE_DEFCONFIG_CMDS` fragment merge. |
| `kernel/kernel_device_modules-6.6/build.config.mtk_kernel_device_modules` | Adds device-module build inputs and includes the MediaTek MGK build configuration. |
| `kernel/kernel_device_modules-6.6/build.config.mtk.aarch64.mgk` | Sources common/arm64 build settings and MGK device-module build settings. |
| `kernel-6.6/build.config.common`, `kernel-6.6/build.config.aarch64` | Common and arm64 build settings sourced by the MGK build config. |
| `kernel-6.6/build.config.gki.aarch64`, `kernel-6.6/build.config.gki` | GKI build settings; a `GKI_BUILD_CONFIG_FRAGMENT` may be sourced when externally provided. |
| `kernel/kernel_device_modules-6.6/kernel/configs/sign.config` | Explicitly unsets `CONFIG_MODULE_SIG_ALL`; appended by the device-modules generator only. |
| `scripts/configs/performance.config` | Optional performance fragment; only the workflow's `performance` choice selects it. |
| `scripts/configs/mountify.config` | Applied by `build_ksu.sh` for all manager choices, including `none`. |
| `scripts/configs/susfs-extra.config` | Comment-only placeholder (“Reserved for future SUSFS options”); not applied. |
| `scripts/configs/lkm-host.config` | Available LKM-oriented fragment; not applied by current `build_ksu.sh`. |
| `scripts/configs/ksu.config`, `sukisu.config`, `kazesu.configs`, `finasu.config`, `bakasu.config` | Conditional manager fragments; at most one is applied. |

Other `kernel/kernel_device_modules-6.6/kernel/configs/` files define
alternative project, debug, architecture, sanitizer, and feature overlays
(including `eng.config`, `userdebug.config`, `16k.config`, `kasan.config`,
`khwasan.config`, `pkvm.config`, `thinmodem.config`, `wifionly.config`, and
other SoC overlays). The audited `build_kernel.sh` passes only the MT6833 and
S96901AA1 overlays and mode `user`; the audited root workflow explicitly
constructs its own fragment list. The unselected alternatives are not
implicitly active.

## Overrides and duplicate declarations

The active device fragment sequence contains 1,259 explicit assignment lines
across the project defconfig and three device overlays, representing 1,101
unique symbols before Kconfig resolution. Repeated assignments occur both
within a file and across files. The following differing declarations were
identified; values to the right of `→` occur later in merge order:

| Option | Earlier declaration(s) → later declaration | Source / effect |
|---|---|---|
| `CONFIG_MTK_MDPM` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_MMINFRA` | `m` (two base declarations) → `n` (two overlay declarations) | Base duplicates plus MT6833 overlay |
| `CONFIG_MTK_MML` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_ARM_FFA_TRANSPORT` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_PKVM_TMEM` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_CONN_LTE_IDC_SUPPORT` | `n` → `y` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_DEVICE_MODULES_MTK_THERMAL` | `y` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_TINYSYS_SCMI` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_SOC_THERMAL_LVTS`, `CONFIG_MTK_PMIC_THERMAL`, `CONFIG_MTK_MD_THERMAL`, `CONFIG_MTK_THERMAL_TRACE`, `CONFIG_MTK_THERMAL_INTERFACE`, `CONFIG_MTK_THERMAL_JATM`, `CONFIG_MTK_VTSKIN_THERMAL`, `CONFIG_MTK_CHARGER_THERMAL`, `CONFIG_MTK_BACKLIGHT_THERMAL`, `CONFIG_MTK_BOARD_THERMAL`, `CONFIG_MTK_WIFI_THERMAL` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_DEVICE_MODULES_REGULATOR_MT6370` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_DPC`, `CONFIG_RT4831A_I2C` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_CUSTOM_KERNEL_IMGSENSOR` | Long sensor list → shorter W2 sensor list | MediaTek defconfig → MT6833 overlay |
| `CONFIG_SND_SOC_MT6985`, `CONFIG_DEVICE_MODULES_SND_SOC_MT6899`, `CONFIG_DEVICE_MODULES_SND_SOC_MT6899_MT6368`, `CONFIG_MTK_USB_OFFLOAD` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_FLASHLIGHT_PT`, `CONFIG_MTK_FLASHLIGHT_PT_STRICT`, `CONFIG_MTK_FLASHLIGHT_DLPT` | each `y` → `n` → `n` | MediaTek defconfig → S96901AA1 → S96901AA1 debug |
| `CONFIG_MTK_FLASHLIGHT_PPB`, `CONFIG_MTK_FLASHLIGHT_THERMAL` | each `y` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_COMMON_CLK_MT6893` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_COMMON_CLK_MT8188` | `m` → `n` | Repeated within MediaTek defconfig |
| `CONFIG_COMMON_CLK_MTK_FREQ_HOPPING_GPUEB` | `y` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_VOW_MAX_PDK_NUMBER` | `2` → `1` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_DEVICE_MODULES_ARM_SMMU_V3`, `CONFIG_DEVICE_MODULES_MTK_SMMU_V3_PMU`, `CONFIG_DEVICE_MODULES_MTK_SMMU_V3_LMU` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_THERMAL_AWARE_SCHEDULING`, `CONFIG_MTK_LEAKAGE_AWARE_TEMP`, `CONFIG_MTK_OPP_MIN`, `CONFIG_MTK_LEAKAGE_HIT`, `CONFIG_MTK_GEARLESS_SUPPORT` | `y`/`m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_TINYSYS_SSPM_V3`, `CONFIG_MTK_TINYSYS_VCP_SUPPORT` | `y`/`m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_SND_SOC_MTK_AUDIO_DSP`, `CONFIG_MTK_AUDIODSP_SUPPORT`, `CONFIG_SND_SOC_MTK_OFFLOAD`, `CONFIG_MTK_ADSP_V1`, `CONFIG_MTK_ADSP_V2` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_TEEGRIS_TEE_SUPPORT` | `m` → `y` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_LPM_MT6899`, `CONFIG_MTK_LPM_MT6989`, `CONFIG_MTK_LPM_MT6991`, `CONFIG_MTK_PMSR` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_LPM_GS_DUMP_SUPPORT` | `n` → `y` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_SWPM_MODULE`, `CONFIG_MTK_SWPM_MT6985`, `CONFIG_MTK_SWPM_MT6983`, `CONFIG_MTK_SWPM_MT6886`, `CONFIG_MTK_SWPM_MT6897`, `CONFIG_MTK_SWPM_MT6989`, `CONFIG_MTK_SWPM_MT6991` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_SLBC`, `CONFIG_MTK_SLBC_IPI`, `CONFIG_MTK_SLBC_TRACE`, `CONFIG_MTK_SLBC_MMSRAM` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_VIDEO_MEDIATEK_VCODEC_V2` | `y` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_SENSORHUB` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_CM_MGR`, `CONFIG_MTK_CM_IPI`, `CONFIG_MTK_CM_MGR_MT6893` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_QOS_MT6893` | `y` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_PERF_IOCTL_MAGT` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_SSC_MODULE` | `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_ULTRASND_PROXIMITY`, `CONFIG_MTK_VDEC_FMT`, `CONFIG_MTK_MMQOS_VCP` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_SCHED_FAST_LOAD_TRACKING` | `y` → `n` | MediaTek defconfig → MT6833 overlay |
| `CONFIG_MTK_MBRAINK`, `CONFIG_MTK_MBRAINK_MT6991`, `CONFIG_MTK_C2PS` | each `m` → `n` | MediaTek defconfig → MT6833 overlay |

The root-manager build applies Samsung security policy after the manager,
SUSFS, and optional fragments: `SECURITY_DEFEX=n` for the five root-manager
entries and `SECURITY_DEFEX=y` for `none`. The corresponding
`SECURITY_DEFEX_USER` setting follows the same policy. This is generated by
`scripts/generate_samsung_security_config.sh`, not duplicated across manager
fragments. In the KSU-Next pipeline, the base also declares
`CONFIG_PM_DEBUG=y` while the MT6833 overlay declares it unset.

The `S96901AA1.config` and `S96901AA1_debug.config` repeat most of the same
values. Four input-booster symbols occur only in the former and are not
explicitly unset by the latter. In addition to differing assignments, the
device sequence contains 62 repeated symbols with same-value declarations.
The KSU-Next sequence contains further repeated declarations because its GKI
base and manager/profile fragments add to the same device settings.

## Kconfig declarations versus values

Kconfig files declare the available symbols, prompt/help text, type, and
dependencies; they do not by themselves establish a selected value. For
example, Samsung DEFEX symbols are declared in
`kernel-6.6/security/samsung/defex_lsm/Kconfig`; DSMS and Kumiho have their
own Samsung Kconfig files. Common options are declared in their kernel
subsystems (for example `fs/overlayfs/Kconfig`, `fs/f2fs/Kconfig`,
`drivers/cpufreq/Kconfig`, and `kernel/bpf/Kconfig`).

No KernelSU or SUSFS Kconfig tree is checked in under the audited repository
paths. The manager integration scripts fetch or stage that source, and the
configuration-only workflow validates the resulting manager `.config` after
`olddefconfig`. The local configuration-only check recorded above covers
`none`; manager settings require running that workflow with the corresponding
manager selection.

## Values that cannot be established by this static audit

The following need the actual build's Kconfig resolution and/or build outputs;
they were not inferred:

- The final resolved values after `make olddefconfig`, including symbols that
  become unavailable, are selected by dependencies, or are rewritten by
  Kconfig.
- The exact current-build contents of `out/obj/.config` or
  `out/dist/kernel.config`; those output files were not generated.
- Which external manager commit is used when ref inputs are omitted, and the
  precise Kconfig symbols/prompts provided by that fetched manager source.
- Whether every optional fragment assignment survives the selected manager's
  Kconfig dependencies. The post-config checks cover named requirements, not
  every symbol in the fragments.
- Whether the tracked `kernel/kernel_device_modules-6.6/.config` corresponds
  to the current branch's exact active build pipeline.
- Effects of build environment and generated build config on compiler,
  module, ABI, or product artifacts beyond the explicit config assignments.

## Files inspected

### Active configuration sources and snapshots

- `kernel-6.6/arch/arm64/configs/gki_defconfig`
- `kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig`
- `kernel/kernel_device_modules-6.6/arch/arm64/configs/a14xm_defconfig`
- `kernel/kernel_device_modules-6.6/arch/arm64/configs/a14xm_00_defconfig`
- `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config`
- `kernel/kernel_device_modules-6.6/kernel/configs/S96901AA1.config`
- `kernel/kernel_device_modules-6.6/kernel/configs/S96901AA1_debug.config`
- `kernel/kernel_device_modules-6.6/kernel/configs/sign.config`
- `kernel/kernel_device_modules-6.6/.config`
- `scripts/configs/bakasu.config`
- `scripts/configs/finasu.config`
- `scripts/configs/kazesu.configs`
- `scripts/configs/ksu.config`
- `scripts/configs/lkm-host.config`
- `scripts/configs/mountify.config`
- `scripts/configs/performance.config`
- `scripts/configs/sukisu.config`
- `scripts/configs/susfs-extra.config`
- `scripts/configs/susfs.config`

### Build, integration, and Kconfig sources

- `build_kernel.sh`
- `.github/workflows/build-kernel.yml`
- `scripts/build_ksu.sh`
- `scripts/check_kernel_config.sh`
- `scripts/susfs/prepare_susfs.sh`
- `kernel/kernel_device_modules-6.6/scripts/gen_build_config.py`
- `kernel/kernel_device_modules-6.6/build.config.mtk_kernel_device_modules`
- `kernel/kernel_device_modules-6.6/build.config.mtk.aarch64.mgk`
- `kernel-6.6/build.config.common`
- `kernel-6.6/build.config.aarch64`
- `kernel-6.6/build.config.gki.aarch64`
- `kernel-6.6/build.config.gki`
- `kernel-6.6/security/samsung/defex_lsm/Kconfig`
- `kernel-6.6/security/samsung/dsms/Kconfig`
- `kernel-6.6/security/samsung/kumiho/Kconfig`
- `kernel-6.6/fs/overlayfs/Kconfig`
- `kernel-6.6/fs/f2fs/Kconfig`
- `kernel-6.6/drivers/cpufreq/Kconfig`
- `kernel-6.6/kernel/bpf/Kconfig`

The repository also contains many unrelated architecture defconfigs,
test/KUnit fragments, Kleaf test configs, alternative device/SoC overlays,
and MediaTek WLAN chipset defconfigs. They are not included in the audited
fragment order above and are not represented as active values for the
SM-A146P/MT6833 build.
