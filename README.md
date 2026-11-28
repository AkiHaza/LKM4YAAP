# YAAP KernelSU LKM builder

This repository builds five loadable KernelSU modules against the YAAP OnePlus SM8650 `seventeen` kernel:

- `kernelsu.ko`: official KernelSU
- `kernelsu_next.ko`: KernelSU-Next
- `bakasu.ko`: [BakaSU](https://github.com/Baka-SU/BakaSU)
- `kowx712.ko`: `KOWX712/KernelSU`
- `backslashxx.ko`: `backslashxx/KernelSU`

The workflow is `.github/workflows/build-lkm.yml`. Start it with **Actions -> Build YAAP KernelSU LKM -> Run workflow**. It downloads and verifies the latest published YAAP kernel build release from [AkiHaza/android_kernel_oneplus_sm8650](https://github.com/AkiHaza/android_kernel_oneplus_sm8650/releases), then checks out the exact kernel and modules commits recorded in that release manifest. The LKM workflow reuses the released kernel build context instead of recompiling the kernel. Each KSU fork runs in its own matrix job with `fail-fast` disabled, so a broken fork does not cancel the other builds. The GitHub Release is titled **Frieren Kernel Release** and contains every debug-stripped `.ko` that completed successfully; its notes and manifest show the YAAP build release and the exact kernel and KSU commits. The Actions artifact retains `manifest.json`, `SHA256SUMS`, the effective YAAP config and the source kernel manifest for diagnostics.

## Loading the module

Use the Manager belonging to the selected KernelSU fork and choose its LKM/module installation flow. Alternatively, upload the matching raw `.ko` in `E:\Code\ksupatcher` and use ksupatcher to patch `init_boot.img`. Do not install more than one of the five modules in the same boot image.

These are kernel modules, not Manager APKs. The Manager must match the fork's protocol and package/signature expectations.

## Compatibility requirements

The module must be loaded by a kernel built from the same YAAP source revision, effective `.config`, generated headers, `Module.symvers`, compiler family and module-signature policy. A module built here is not a generic GKI module.

The workflow uses the `CONFIG_MODULE_SIG_PROTECT=y` setting recorded by the selected YAAP build release. YAAP permits unsigned modules under this setting unless they violate its protected-symbol rules; it is not equivalent to `CONFIG_MODULE_SIG_FORCE=y`. The LKM workflow cannot override the released kernel configuration. The release context is checked to reject `CONFIG_MODULE_SIG_ALL=y` and `CONFIG_MODULE_SIG_FORCE=y`, because the standalone modules are intentionally unsigned.

The workflow keeps YAAP's `CONFIG_MODVERSIONS=y`. The KernelSU LKMs need an
empty `__versions` section: YAAP's module loader rejects a module with no
`__versions` section unless force-loading is enabled, while the KernelSU
loaders relocate unresolved imports from kallsyms rather than providing CRCs.

BakaSU is built with its tracepoint hook and with manual hook/SUSFS disabled. The YAAP source is not modified with the simonpunk SUSFS patch, so enabling BakaSU manual hook or SUSFS would not be a valid default for this tree.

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
for KernelSU's kallsyms-based loader. The official, Next, BakaSU, KOWX712,
and backslashxx loaders resolve undefined kernel symbols from `/proc/kallsyms`
before calling `init_module`; their modules therefore require an empty
`__versions` section rather than CRC entries for imports. The workflow uses
upstream KernelSU's symbol checker to require every undefined import to exist
in the built YAAP `vmlinux` before publishing, and still verifies ELF architecture
and `vermagic`. A successful build does not prove that the running phone has
the same symbols or that its loader can read their addresses; device testing
remains required.

The workflow also rejects configurations without `MODULES`, `KALLSYMS`, or
`KALLSYMS_ALL`, and rejects `CONFIG_TRIM_UNUSED_KSYMS`, because those settings
cannot produce a generally loadable KernelSU LKM.

KOWX712 additionally requires `KPROBES`, `EXT4_FS`, and
`HAVE_SYSCALL_TRACEPOINTS` in the effective YAAP configuration.

Each KSU source clone resolves `refs/heads/<branch>` with `git ls-remote` and verifies its checked-out commit. The YAAP kernel and modules source clones use the exact commits recorded in the verified build release manifest.

The release supplies the generated headers, `Module.symvers`, `vmlinux` and host build tools; the workflow restores them beside those matching source trees and applies the external-module linker compatibility fix. BakaSU is built with its multi-manager tracepoint configuration.

For backslashxx/KernelSU, older layouts receive a versioned ARM64 sucompat fix. If
branch-link scanning cannot find the YAAP 6.1 call site, the already-installed
64-bit syscall-table fallback is retained instead of being unconditionally
restored. This allows `/system/bin/su` from 64-bit applications to reach
`ksud` on the affected YAAP builds.
Recent backslashxx revisions already protect each native/compat `execve` and
`execveat` fallback separately. If the legacy patch no longer applies, the
workflow verifies all ten upstream success guards before proceeding without
it; unrecognized layouts still fail the build. Release notes and the manifest
record whether fallback protection came from upstream or the local patch.

Device comparisons report an `arm64CpuIdentity` mismatch with backslashxx,
while KOWX712, the previously built ReSukiSU variant, and a boot without
KernelSU show no mismatch. BakaSU has not yet been tested in this comparison. This
identifies backslashxx as the trigger; the responsible hook is still unknown.
Set the workflow input `backslashxx_branch_link` to `false` to build a
diagnostic variant that skips its optional ARM64 inline worker and retains
the syscall-table hooks. The input defaults to `true`. This experiment
isolates the sucompat branch-link worker, not every backslashxx text patch,
and requires a fresh boot, a repeat of the CPU identity probe, and a
`su -c id` check from an authorized app. The setting and applied patches are
recorded in the release notes and manifest.

KOWX712's main branch uses an ARM64 syscall dispatcher and a `sys_enter`
tracepoint for sucompat. It does not contain backslashxx's
`branch_link_hook_arm64.c` or its execve call-site scan, so the backslashxx
fallback patch is not applied to `kowx712.ko`. KOWX712's separate
`build-xx-lkm.yml` builds a patched backslashxx variant; this workflow builds
KOWX712's own `master` branch instead. Its tracepoint handler skips 32-bit
compat tasks, so do not assume identical compat su behavior across the two
forks.
