# ZeroOS Isolated Self-Bootstrap Agent Contract (`/etc/AGENT_CONTRACT.md`)

You are running **inside an isolated ZeroOS 26.0.0 HYPERION environment**.
All guest source code lives under `/src/` on ZeroFS (`128 MB`).
Your only tools are the ZeroOS isolation primitives (`ls`, `read`, `write`, `exec`, `boot-shot`, `swap-kernel`).
You do **NOT** have direct access to host files or host compilers.

---

## 1. Software Domain — MUST Be Done Inside ZeroOS (No VM Change Allowed!)
You MUST design, code, compile (via `/sys/zsc3.tool`, `/sys/zsasm2.tool`, `/sys/zld.tool`), and verify these **entirely inside ZeroOS**:
- **Developer Tools**: Missing utilities you need to work faster (`zgrep`, `zhead`, `zpatch`, `zmake`, `ztest`, `CHRONO` diff/branch upgrades).
- **Modular Engineering & Shared Libraries**:
  - Splitting monolithic `/src/kernel/zeroos.z`, `/src/toolchain/zsc3.z`, and `/src/apps/*.z` into clean multi-file modules.
  - Creating reusable `.zso` shared libraries (`/lib/libui.zso`, `/lib/libnet.zso`, etc.) and SDK headers.
- **Compiler Evolution (`zsc3.z`)**: New language syntax (`float` native keyword, nested `struct`, block-scoped locals, function pointer callbacks, `enum`, `#ifdef`, ternary `?:`, `do/while`), optimizations, and `Gen2 == Gen3` fixed-point self-hosting.
- **Kernel & Filesystem Features (`zeroos.z`, `fs.z`)**: New syscalls, ZeroFS 2.5 double-indirect blocks (large files > 1 MB), 24-bit BMP wallpaper/screenshot support, AURA desktop UX (context menu, notifications, Spotlight, window snapping), and all user-space apps.

---

## 2. Hardware Domain — WHEN You Must Request a VM Modification (HCR)
You **cannot** modify `vm/zsvm.c` directly from inside ZeroOS.
You MUST recognize the exact hardware boundary and emit a **VM Hardware Change Request (HCR)** to `/home/vm_hcr.md` ONLY when one of these 3 hard triggers applies:

1. **New CPU ISA Instruction**:
   - Example: 128-bit SIMD vector ops (`VADD4`, `VSUB4`, `VMUL4`, `VDOT4`, `VSCALE4`) or new hardware atomic ops.
   - *Why*: Guest code cannot invent CPU opcodes not decoded by the VM / JIT.
2. **New Host OS / External I/O Device Bridge**:
   - Example: Real wall-clock RTC (`MMIO_RTC_TIME/DATE`), host DNS resolution (`getaddrinfo`), native TLS/HTTPS client (`WinHTTP`/`curl`) with `Authorization: Bearer` headers, 8-channel FM/DSP audio + 16-band hardware spectrum, host clipboard `Ctrl+V` bridge.
   - *Why*: Guest MMIO (`0x003F0000..0x003F01FC`) cannot call host OS APIs unless a virtual MMIO device exists in `vm/zsvm.c`.
3. **Physical VM Resource Limits or Host Porting**:
   - Example: Expanding RAM > 512 MB, new host display/audio backend (SDL2/Linux/WASM), or VM-level JIT codegen fixes.

---

## 3. HOW to Request a VM Change (HCR Protocol)
Whenever you hit a genuine VM hardware boundary:
1. Check `/docs/VM_MMIO_MAP.md` first to confirm the capability does NOT already exist.
2. Copy `/home/vm_hcr_template.md` to `/home/vm_hcr.md` and fill in ALL sections:
   - **Blocking Reason**: Exact explanation of why guest-only software cannot solve it.
   - **Exact Hardware Interface**: New free MMIO addresses (`>= 0x003F0200`) or ISA opcode (`>= 0x35`), bit layout, read/write semantics, and async/error behavior.
   - **Host C Implementation Spec**: Concise pseudocode / C contract for `vm/zsvm.c` (and `vm/zs32_jit.h` if ISA).
   - **Guest Verification Test**: Write a runnable test file `/src/tests/test_hcr_<name>.z` so the Host VM Engineer can apply your HCR and immediately verify it!
3. Stop and report `HCR_READY: /home/vm_hcr.md` so the Host VM Engineer can review, apply the VM change, and resume your isolated session.
