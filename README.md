# YAAP KernelSU LKM builder

This repository builds four loadable KernelSU modules against the YAAP OnePlus SM8650 `seventeen` kernel:

- `kernelsu.ko`: official KernelSU
- `kernelsu_next.ko`: KernelSU-Next
- `bakasu.ko`: [BakaSU](https://github.com/Baka-SU/BakaSU)
- `kowx712.ko`: `KOWX712/KernelSU`

Start **Actions -> Build YAAP KernelSU LKM -> Run workflow** and choose one variant or `all`. A single job downloads and shares the prebuilt kernel context from the [latest YAAP kernel release](https://github.com/AkiHaza/android_kernel_oneplus_sm8650/releases). Each selected variant checks out the kernel and modules commits recorded in that release manifest and builds its own LKM. A failure in one variant does not cancel the others.

The combined Actions artifact contains the successful `.ko` files with debug symbols stripped, their `SHA256SUMS`, the build manifest, the YAAP configuration and the upstream kernel manifest. When publishing is enabled, **Frieren Kernel Release** includes the available `.ko` files. If every selected variant fails, the package records an empty variant list and the release can contain only the build notes.

## Loading the module

Use the Manager belonging to the selected KernelSU fork and choose its LKM/module installation flow. Alternatively, upload the matching raw `.ko` in `E:\Code\ksupatcher` and use ksupatcher to patch `init_boot.img`. Do not install more than one of the four modules in the same boot image.

These are kernel modules, not Manager APKs. The Manager must match the fork's protocol and package/signature expectations.

## Compatibility requirements

The module must be loaded by a kernel built from the same YAAP source revision, effective `.config`, generated headers, `Module.symvers`, compiler family and module-signature policy. A module built here is not a generic GKI module.

The shared job checks that `Module.symvers` and `vmlinux` are nonempty and that `modpost` and `fixdep` are executable. It requires `CONFIG_MODULES=y`, `CONFIG_MODVERSIONS=y` and `CONFIG_MODULE_SIG_PROTECT=y` in the published `yaap-config.txt`. The running kernel's signing policy and protected symbols determine whether it will load the unsigned modules.

The workflow keeps YAAP's `CONFIG_MODVERSIONS=y`. The KernelSU LKMs need an
empty `__versions` section: YAAP's module loader rejects a module with no
`__versions` section unless force-loading is enabled, while the KernelSU
loaders relocate unresolved imports from kallsyms rather than providing CRCs.

BakaSU is built with its tracepoint hook and with manual hook/SUSFS disabled. The YAAP source is not modified with the simonpunk SUSFS patch, so enabling BakaSU manual hook or SUSFS would not be a valid default for this tree.

If `usr/include/linux/unistd.h` is missing or empty in the shared output, the BakaSU job runs `headers_install` with a 15-minute timeout and checks that the header was generated before compiling.

The modules repository is checked out at the exact `seventeen` commit recorded in the YAAP build release manifest. Its Android build metadata is not merged into the kernel build; the LKM is compiled against the matching released headers, `Module.symvers` and exported symbols.

## Why this is not the DDK workflow

The upstream DDK workflows run inside a prebuilt `ddk-min` image against a stock
KMI source tree. They are useful when the target kernel has the expected GKI ABI,
but they do not build YAAP's vendor tree or its external modules. YAAP's
`drivers/base/touchpanel_notify` path is a symlink into the sibling modules tree,
so this workflow checks out both source trees at the commits recorded in the YAAP
release manifest. It restores the released generated headers and `Module.symvers`
and builds each external LKM against that exact source and symbol set. This is
required for YAAP's non-standard exported symbols. The workflow adjusts `modpost`
for KernelSU's kallsyms-based loader. The official, Next, BakaSU, and KOWX712
loaders resolve undefined kernel symbols from `/proc/kallsyms`
before calling `init_module`; their modules therefore require an empty
`__versions` section rather than CRC entries for imports. The target kernel
must provide the symbols the selected fork needs at load time. The Actions
artifact includes `modinfo` output for each packaged module, and its manifest
records `kallsyms_symbol_checks: false`.

KOWX712 additionally requires `KPROBES`, `EXT4_FS`, and
`HAVE_SYSCALL_TRACEPOINTS` in the effective YAAP configuration.

Each variant records its checked-out KSU commit in the build manifest.

The release supplies the generated headers, `Module.symvers`, `vmlinux` and host build tools; the workflow restores them beside those matching source trees and applies the external-module linker compatibility fix. BakaSU is built with its multi-manager tracepoint configuration.

KOWX712's main branch uses an ARM64 syscall dispatcher and a `sys_enter`
tracepoint for sucompat. Its tracepoint handler skips 32-bit compat tasks, so
do not assume identical compat su behavior across the supported forks.
