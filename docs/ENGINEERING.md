# ZeroStack Engineering Standards & Naming Guidelines

## 1. Clean-Room First-Principles Implementation
- **Zero Third-Party Code**: Every subsystem in ZeroStack — from the ZS-32 hardware VM (`vm/zsvm.c`, using only OS platform Win32/Winsock2 primitives) through the 5-stage bootstrap chain, ZLang 4.5 compiler (`zsc3`), assembler (`zsasm2`), linker (`zld`), microkernel (`zeroos.z`), ZeroFS 2.0, shared libraries (`.zso`), and all user-space applications — MUST be independently designed and implemented from first principles, architecture, and public standards.
- **Public Standard Constants Only**: Only mathematically defined constants mandated by open public specifications (such as FIPS 180-4 SHA-256 round constants/IVs, IEEE-754 bit layouts, CRC-16/CCITT polynomials, HTTP/1.0 wire headers) may be used. Never copy or paste third-party source code.
- **Full Regression Discipline**: Every new release must ship dedicated end-to-end automated verification (`tests/verify_os<N>.ps1`), visual screenshot inspection, and pass 100% of all prior release regression suites with zero regressions.

## 2. Independent Creative Naming Convention
- **Avoid Generic `z*` / `Zero*` Clones**: Starting with ZeroOS 23.0, new subsystems, shared libraries, CLI tools, and desktop applications MUST use distinctive, evocative, standalone names rather than prepending `z` or `Zero` to existing Unix/Linux software names (e.g., avoid `ZeroSQL`, `ZeroGit`, `ZeroSheet`, `ZeroAI`).
- **Aesthetic & Practical Criteria**:
  - **Evocative Identity**: Choose names with strong conceptual imagery fitting a self-built sci-fi / cyber-industrial computing civilization:
    - Database Engine → **`STRATA`** (layered structured persistence; CLI `strata`, `/var/strata/*.sdb`)
    - Version Control → **`CHRONO`** (content-addressed time machine; CLI `chrono init / add / snap / log / status / diff / rewind`)
    - Future Neural Engine → **`SYNAPSE`** / **`CORTEX`**
    - Future Formula Spreadsheet → **`PRISM`** / **`LATTICE`**
  - **Compact UI & CLI Ergonomics**: Prefer 4–8 uppercase letters so names fit cleanly in window titlebars, Start Menu entries, taskbar tabs, and fast Shell commands.
  - **Legacy Compatibility**: Existing pre-23.0 binary paths and aliases (`/bin/wshell.app`, `/bin/zstore.app`, `/bin/zdbg.app`, etc.) remain preserved so all historical test suites and boot scripts stay 100% backward-compatible.
