# Optional kernel features

The workflow supports two source/build combinations: the checked-in Linux
6.6.89 Android Common Kernel tree using its existing Make pipeline, and the
Samsung Linux 6.6.127 tree using its `a14xm` / MT6833 KLEAF build. The Samsung
path uses the repository's `gen_build_config.py` and device-modules `build.sh`
entrypoints; it does not invoke the ACK Make build pipeline. Shared feature
fragments are passed into KLEAF as a final device config overlay. `default`
profile values add no profile fragment and preserve the selected source's
configuration. The required ZRAM configuration is fixed for both targets:
`CONFIG_ZRAM=y`, `CONFIG_ZSMALLOC=y`, and `CONFIG_ZRAM_WRITEBACK=y`.
The optional fragment is merged after the existing root-manager, device, SUSFS,
and performance fragments; `olddefconfig` resolves dependencies, and the build
fails if a selected supported feature does not survive in the final `.config`.

## Workflow inputs

| Input | Default | Effect and dependencies |
| --- | --- | --- |
| `kernel_source` | `6.6.89` | `6.6.89` selects the checked-in ACK source and Make pipeline. `6.6.127` clones the Samsung source and uses native KLEAF/Bazel targets for the `a14xm` project. |
| `ksu` (existing) | `finasu` | Selects one root manager. `ksun` maps to the existing KernelSU-Next build; `all` builds separate manager matrix entries. Root managers are not combined. |
| `susfs` | `true` | Runs the existing SUSFS source integration and config fragment for compatible managers. Requires the manager-specific integration in `scripts/susfs/prepare_susfs.sh`; KazeSU does not support this integration and logs a warning while skipping it. BakaSU's checked-in integration requires SUSFS, so disabling SUSFS with BakaSU is rejected. |
| `droidspaces` | `false` | Applies the Android 15 6.6-compatible `fix_sysvipc_kabi_6_7_8.patch` for SYSVIPC ABI padding, then enables SYSVIPC, POSIX message queues, IPC/PID/user namespaces, devtmpfs, relevant netfilter matches/targets, IP-SET and IP-SET hash sets. The patch is fetched from WildKernels' kernel patch repository and must apply cleanly before configuration continues. |
| `nomount` | `false` | Runs the upstream NoMount `kernel/setup.sh` integration in `kernel-6.6`, creating `fs/nomount` and `CONFIG_NOMOUNT`. It is independent of SUSFS and Droidspaces: toggles may be enabled separately. Setup failure or a missing `CONFIG_NOMOUNT` definition stops the build explicitly. |
| `lto_mode` | `default` | `default` leaves source defaults unchanged; `none` selects `CONFIG_LTO_NONE`; `thin` selects `CONFIG_LTO_CLANG_THIN`; `full` selects `CONFIG_LTO_CLANG_FULL`. Thin/full depend on Clang/LLD architecture support. Full LTO is marked experimental in this kernel's `arch/Kconfig`; a failed final config check reports the unmet dependency. |
| `performance_profile` (existing) | `balanced` | `performance` applies `scripts/configs/performance.config` (schedutil/performance governors, PSI, utilization clamping and scheduler stats). `balanced` and `none` do not add that fragment. |
| `memory_profile` | `default` | `expanded` enables `SWAP`, `KSM`, and `COMPACTION`; symbols are defined in the checked-in memory Kconfig. These options increase functionality/resources and are not disabled by the default profile. |
| `storage_profile` | `default` | `expanded` enables MQ-Deadline, Kyber, BFQ, and NTFS3. Scheduler symbols are from `block/Kconfig.iosched`; NTFS3 is the in-tree `fs/ntfs3` driver. Existing EXT4/F2FS/EROFS/FUSE configurations remain unchanged. |
| `network_profile` | `default` | `expanded` enables the in-tree BBR (v1), CUBIC, and Westwood congestion-control implementations. It does not claim BBRv3 support. |
| `debugging_profile` | `default` | `expanded` enables Ftrace, the function tracer, Kprobe events, and kallsyms. Kprobes remain enabled as required by existing root-manager integrations. Tracing can add overhead. |
| ZRAM configuration | Fixed | Both targets require built-in ZRAM, ZSMALLOC, and ZRAM writeback. Kconfig requires ZRAM dependencies, ZRAM selects ZSMALLOC, and writeback depends on ZRAM. Runtime writeback still needs a backing device configured by userspace. |
| `ipv6_nat_ipset` | `false` | Enables `IPV6`, `IP6_NF_NAT`, and `IP_SET` together, built in. When false, IPv6 NAT and IP-SET are explicitly disabled; existing IPv4 NAT is not changed. |
| `ttl_support` | `false` | Enables the in-tree IPv4 `IP_NF_TARGET_TTL` and IPv6 `NETFILTER_XT_TARGET_HL` targets. This is configuration support only; userspace firewall rules are still required. |

Configuration-only mode always processes both kernel targets, independent of
the `kernel_source` selection. It completes Kconfig processing, validates each
actual final `.config`, and uploads one `MAJESTY-CONFIG-AUDIT.zip` containing
both configurations, per-target reports, and a symbol-by-symbol comparison.
For 6.6.127 it builds KLEAF's kernel config target, including `olddefconfig`,
without invoking the kernel compilation target. If multiple root managers are
selected, the archive organizes each matching manager variant under both
kernel-version directories.

## Device settings and support limits

The main kernel Kconfig and MT6833 device-module Kconfig were checked before
adding each generated symbol. The build already includes the MT6833 GPU
frequency/DVFS and power-throttling configuration via
`kernel/configs/mt6833_overlay.config` and the MediaTek device defconfig. These
device-critical GPU and thermal settings are intentionally not exposed as
disable switches. GPU and thermal config selections are verified in the
SM-A146P/MT6833 fragments; they have not been runtime-tested on-device, and no
new GPU/thermal tuning is claimed.

The source contains CPU-frequency governors, schedutil, performance, powersave,
EAS/utilization-clamping support, PSI, scheduler stats, thermal management,
CPU thermal, Samsung battery/MediaTek power-management drivers, and the
EXT4/F2FS/EROFS/FUSE/NTFS3 filesystems. Existing source/device fragments keep
the device-required settings enabled. CPU governor/performance configuration
continues to use `performance_profile`; memory, storage, network, and tracing
additions are grouped in profiles rather than thousands of raw Kconfig inputs.

The following requested items are **not exposed as workflow inputs** because
this branch contains no matching integration patch or verified Kconfig
implementation: BBG (not identifiable as a kernel feature in this
source), Unicode fix patches, NTsync, BBRv3, and generic
optimization patches. The kernel has ordinary Unicode filesystem support and
BBR v1, but neither establishes the requested Unicode fix or BBRv3. KernelSU-Next
is already selected by the existing mutually exclusive `ksu` root-manager
input; it is not added as a separate checkbox that could conflict with another
root.

## Verification sources

* `kernel-6.6/arch/Kconfig` — ThinLTO/Full LTO support and dependencies.
* `kernel-6.6/drivers/block/zram/Kconfig` and `kernel-6.6/mm/Kconfig` — ZRAM, ZSMALLOC, and writeback dependencies.
* `kernel-6.6/net/ipv6/netfilter/Kconfig` and `kernel-6.6/net/netfilter/ipset/Kconfig` — IPv6 NAT and IP-SET.
* `kernel-6.6/net/ipv4/netfilter/Kconfig` and `kernel-6.6/net/netfilter/Kconfig` — TTL/hop-limit targets.
* `kernel-6.6/block/Kconfig.iosched`, `kernel-6.6/fs/ntfs3/Kconfig`, `kernel-6.6/net/ipv4/Kconfig`, and `kernel-6.6/kernel/trace/Kconfig` — profiles.
* `kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config` — MT6833 GPU configuration.

No kernel source file or kernel version is changed by these workflow controls.
