          MAJESTY Custom Kernel

<p align="center">
  <img src="https://github.com/MAJESTY-alt/SM-A146U-P--GKI-2.0/blob/ef456b63a6c590b0b48e5733a10047a2c983933b/docs/1796624250362.jpg" alt="MAJESTY Custom Kernel" width="100%">
</p><p align="center">
  A custom GKI kernel built for the.           Samsung Galaxy A14 5G
</p><p align="center">
  `SM-A146P` · `Kernel 6.6-89`
</p>---

About

MAJESTY Custom Kernel is a community-focused custom kernel project for the Samsung Galaxy A14 5G (SM-A146P).

The project provides multiple built-in root options, allowing users to choose their preferred root solution when building the kernel.

Supported Root Solutions

- FinaSU
- SukiSU Nova
- KazeSU
- KernelSU Next

Each root flavor is built as a separate kernel variant.

Installation Methods

● TWRP RECOVERY

● KERNEL FLASHER

Built-In Mode

<sup>Recommended · Primary build configuration</sup>

The selected root solution is integrated directly into the kernel during compilation.

- Root support is built into the kernel.
- No separate kernel root module is required.
- This is the primary configuration provided by this project.

LKM Mode

<sup>Experimental · Not tested yet</sup>

LKM (Loadable Kernel Module) is a separate installation approach in which the root driver is loaded as a kernel module.

⚠️ Warning: LKM builds have not been tested on the target device. Compatibility and stability are not confirmed.

Built-In mode is recommended. Do not assume LKM builds are ready for daily use until device testing has been completed.

Device Compatibility

Device| Model| Status
Samsung Galaxy A14 5G| SM-A146P| Target device

Build environment

- Platform: MediaTek MT6833
- Kernel: Linux 6.6-89
- Android target: Android 15
- Kernel architecture: GKI 2.0
- Architecture: ARM64

«Builds are intended for the listed device. Do not flash them on other models just because they share a similar name or chipset.»

Root Manager Applications

Official upstream projects and manager downloads:

Root Flavor| Official Project / Manager

● FinaSU| "GitHub" (https://github.com/LyraVoid/FinaSU) · 

● SukiSU Nova| "GitHub" (https://github.com/SukiSU-Nova/SukiSU-Nova) · 

● KazeSU| "GitHub" (https://github.com/KazeSU/KazeSU) · 

● KernelSU Next| "GitHub" (https://github.com/KernelSU-Next/KernelSU-Next) · 

Use the manager that matches the root flavor included in your kernel build.

Build Variants

Available root flavor selections:

- "finasu"
- "sukisu"
- "kazesu"
- "next"
- "all"
-  — builds all supported root variants

Disclaimer

This project is provided for development, testing and educational purposes.

- Flashing a custom kernel carries risks.
- Always keep a copy of your original boot image and important data.
- Make sure the build matches your exact device model.
- LKM support is experimental and has not been tested on the target device.
- The project is not affiliated with Samsung or the upstream root-solution developers.

Credits

Thanks to the developers and maintainers of FinaSU, SukiSU Nova, KazeSU, KernelSU Next, and the open-source Android kernel community.

---

<p align="center">
  **MAJESTY CUSTOM KERNEL**
  <br>
  Built for the Galaxy A14 5G.
</p>
