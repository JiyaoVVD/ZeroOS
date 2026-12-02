# ZeroStack (ZS-32 v4.0) Architecture, Hardware MMU & ZeroOS 3.0 ABI Specification

## 1. Virtual Hardware Architecture (v4.0)

- **CPU**: ZS-32 (32-bit little-endian RISC-like, fixed 32-bit instructions, 44 opcodes including hardware `ECALL` and `ERET`)
- **Registers**: `R0` (hardwired zero), `R1`–`R12` (GPR), `R13` (`FP`), `R14` (`SP`), `R15` (`LR`), `PC`
- **Privilege Modes**:
  - `PRIV_KERN (0)`: Direct physical memory access (`0x00000000`–`0x007FFFFF`), full MMIO access, interrupt/MMU control.
  - `PRIV_USER (1)`: All instruction fetches and data loads/stores translate through the 4 KB hardware MMU page table pointed to by `MMIO_PTBR`. Direct access to unmapped pages, kernel RAM, VRAM, or MMIO raises a hardware Page/Protection Fault (`cause = 3`) jumping to `MMIO_FAULT_VEC` in `PRIV_KERN`.
- **Hardware 4 KB Single-Level Paging MMU**:
  - Covers the 4 MB user virtual address space (`VA 0x00000000`–`0x003FFFFF`) via a 4 KB aligned page table of 1024 × 32-bit PTEs (`VPN = VA >> 12`).
  - **PTE format**: `PA_base[31:12] | reserved[11:3] | U[2] | W[1] | V[0]`
    - `PTE_V (1)`: Valid mapping
    - `PTE_W (2)`: Writable
    - `PTE_U (4)`: User-mode accessible
- **Physical RAM**: 8 MB byte-addressable (`0x00000000`–`0x007FFFFF`)
  - `0x00000000`–`0x0007FFFF` (512 KB): ZeroOS 3.0 Microkernel + Preemptive MMU Scheduler + Window Compositor
  - `0x00080000`–`0x000BFFFF` (256 KB): Fullscreen Legacy App Slot (`.app`)
  - `0x000C0000`–`0x000FFFFF` (256 KB): In-OS Toolchain Slot (`zsc3.tool` / `zsasm2.tool`)
  - `0x00100000`–`0x0017FFFF` (512 KB): RAM-Pipe DMA Buffers A & B
  - `0x00180000`–`0x0018FFFF` ( 64 KB): ZeroFS Metadata Cache & Trap/Context Save
  - `0x00190000`–`0x00193FFF` ( 16 KB): 4 × 4 KB Hardware Page Tables (`PT[0..3]`)
  - `0x001C0000`–`0x0023FFFF` (512 KB): Fullscreen App Heap / Compiler Scratch
  - `0x00240000`–`0x002BFFFF` (512 KB): 4 × 128 KB Double-Buffered Window Framebuffers (64 KB Front + 64 KB Back)
  - `0x002C0000`–`0x002FE7FF` (256 KB): 320×200×32bpp Desktop Compositor Backbuffer
  - `0x00300000`–`0x0033FFFF` (256 KB): Kernel Thread Stacks (32 KB/PID) & Fullscreen App Stack
  - `0x00340000`–`0x0037FFFF` (256 KB): Tool Stack / Kernel IRQ Stack / Kernel Trap Stack / Kernel Main Stack
  - `0x00380000`–`0x003BE7FF` (256 KB): 320×200×32bpp VRAM (`0x00RRGGBB`)
  - `0x003F0000`–`0x003FFFFF` ( 64 KB): MMIO Hardware Registers (Kernel-only under MMU)
  - `0x00400000`–`0x007FFFFF` (  4 MB): **4 × 1 MB Isolated User Process Physical Arenas (`U0..U3`)**
- **Virtual Disk**: 4096 sectors × 512 bytes = 2 MB (`zeroos.img`), formatted with **ZeroFS**

## 2. MMIO Register Map (`0x003F0000`)

| Address      | Name               | Access | Description |
|--------------|--------------------|--------|-------------|
| `0x003F0000` | `MMIO_KEY_STATE`   | R      | Held game key bitmask |
| `0x003F0004` | `MMIO_KEY_EVENT`   | R      | Pop game key press FIFO |
| `0x003F0008` | `MMIO_TIMER_MS`    | R      | Monotonic ms since boot |
| `0x003F000C` | `MMIO_FRAMES`      | R      | VSYNC frame count |
| `0x003F0010` | `MMIO_VSYNC`       | W      | Present VRAM & sync 60 Hz |
| `0x003F0014` | `MMIO_RAND`        | R      | 32-bit hardware xorshift PRNG |
| `0x003F0018` | `MMIO_MOUSE_X`     | R      | Mouse X (`0..319`) |
| `0x003F001C` | `MMIO_MOUSE_Y`     | R      | Mouse Y (`0..199`) |
| `0x003F0020` | `MMIO_SER_IN`      | R      | Serial / RAM-Pipe input byte (`-1` EOF) |
| `0x003F0024` | `MMIO_SER_OUT`     | W      | Serial / RAM-Pipe output byte |
| `0x003F0028` | `MMIO_DBG_OUT`     | W      | Debug stderr byte |
| `0x003F0030` | `MMIO_DISK_SEC`    | R/W    | Disk sector (`0..4095`) |
| `0x003F0034` | `MMIO_DISK_ADDR`   | R/W    | DMA RAM physical address (Lower 4MB or Upper 4MB Arenas) |
| `0x003F0038` | `MMIO_DISK_CMD`    | W      | `1`=Read sector, `2`=Write sector |
| `0x003F0040` | `MMIO_AUD_FREQ`    | W      | Audio frequency Hz (0=mute) |
| `0x003F0044` | `MMIO_AUD_CTRL`    | W      | `[7:0]` vol, `[9:8]` wave (0=sq, 1=saw, 2=noise) |
| `0x003F0050` | `MMIO_EXIT`        | W      | Halt VM with exit code |
| `0x003F0054` | `MMIO_TRAP_VEC`    | R/W    | Hardware `ECALL` trap handler PC |
| `0x003F0058` | `MMIO_EPC`         | R/W    | Saved Exception / Interrupt PC |
| `0x003F005C` | `MMIO_IRQ_VEC`     | R/W    | Hardware Timer IRQ handler PC |
| `0x003F0060` | `MMIO_MOUSE_BTN`   | R      | Mouse buttons (`bit0`=Left, `bit1`=Right) |
| `0x003F0064` | `MMIO_CHAR_IN`     | R      | Pop ASCII/Nav key FIFO (`0x80..83`=Arrows, `0x85`=F5) |
| `0x003F0068` | `MMIO_IRQ_EN`      | R/W    | Global Interrupt Enable (`0`/`1`) |
| `0x003F006C` | `MMIO_IRQ_PERIOD`  | R/W    | Timer IRQ period in CPU cycles (`0`=off) |
| `0x003F0070` | `MMIO_PIPE_MODE`   | R/W    | `bit0`=redirect `SER_IN`, `bit1`=redirect `SER_OUT` |
| `0x003F0074` | `MMIO_PIPE_IN_ADR` | R/W    | Pipe input base address |
| `0x003F0078` | `MMIO_PIPE_IN_LEN` | R/W    | Pipe input byte length |
| `0x003F007C` | `MMIO_PIPE_IN_POS` | R/W    | Pipe input cursor |
| `0x003F0080` | `MMIO_PIPE_OUT_ADR`| R/W    | Pipe output base address |
| `0x003F0084` | `MMIO_PIPE_OUT_CAP`| R/W    | Pipe output capacity |
| `0x003F0088` | `MMIO_PIPE_OUT_LEN`| R/W    | Pipe bytes written |
| `0x003F008C` | `MMIO_IRQ_CAUSE`   | R      | Last trap/IRQ cause (`1`=Timer IRQ, `2`=ECALL, `3`=Page/Prot Fault) |
| `0x003F0090` | `MMIO_CYCLES_LO`   | R      | Low 32 bits of total CPU cycle counter |
| `0x003F0094` | `MMIO_PREV_IRQ_EN` | R      | Saved `irq_enable` prior to `ECALL` |
| `0x003F0098` | `MMIO_PTBR`        | R/W    | 4 KB aligned Page Table Base Physical Address |
| `0x003F009C` | `MMIO_MMU_EN`      | R/W    | Hardware MMU Enable (`0`=off, `1`=on for `PRIV_USER`) |
| `0x003F00A0` | `MMIO_NEXT_PRIV`   | R/W    | Privilege level loaded atomically on next `ERET` (`0`=Kern, `1`=User) |
| `0x003F00A4` | `MMIO_FAULT_VEC`   | R/W    | Hardware Page/Protection Fault handler PC |
| `0x003F00A8` | `MMIO_FAULT_ADDR`  | R      | Faulting Virtual Address |
| `0x003F00AC` | `MMIO_CUR_PRIV`    | R      | Current CPU privilege (`0`=Kern, `1`=User) |
| `0x003F00B0` | `MMIO_PREV_PRIV`   | R      | Privilege level prior to last trap/IRQ/fault |
| `0x003F00B4` | `MMIO_XLAT_VA`     | R/W    | Hardware VA→PA lookup via `MMIO_PTBR` (`-1` if unmapped/non-user) |

## 3. Instruction Encoding (32-bit Little-Endian)

- **R-type**: `op[31:26] | rd[25:22] | rs1[21:18] | rs2[17:14] | 0[13:0]`
- **I-type / B-type**: `op[31:26] | rd[25:22] | rs1[21:18] | 0[17:14] | imm14[13:0]`
- **U-type**: `op[31:26] | rd[25:22] | 0[21:18] | uimm18[17:0]` (`rd = uimm18 << 14`)
- **J-type**: `op[31:26] | rd[25:22] | simm22[21:0]` (`rd = PC+4; PC += simm22 << 2`)
- **Opcode `0x2B` (`ECALL`)**: `prev_priv = priv_mode; priv_mode = PRIV_KERN; prev_irq_en = irq_enable; irq_enable = 0; LR = PC + 4; PC = MMIO_TRAP_VEC`
- **Opcode `0x2C` (`ERET`)**: `priv_mode = next_priv; irq_enable = 1; PC = MMIO_EPC` (Kernel-only; User-mode `ERET` triggers a privilege fault)

## 4. ZeroOS 3.0 Syscall ABI (`ECALL`)

Arguments in `R1=num, R2=a1, R3=a2, R4=a3, R5=a4`; return value in `R1`. All pointer arguments from `PRIV_USER` are safely translated page-by-page via `MMIO_XLAT_VA`.

| Syscall # | Name | Arguments | Description |
|-----------|------|-----------|-------------|
| `0` | `SYS_EXIT` | `(code)` | Exit user process (kills PID & schedules next for `PRIV_USER`, or returns from fullscreen app) |
| `1` | `SYS_FS_READ` | `(name, dst, max)` | Read ZeroFS file into RAM (user VA safe) |
| `2` | `SYS_FS_WRITE` | `(name, src, len, flags)` | Create/overwrite file on ZeroFS (user VA safe) |
| `3` | `SYS_FS_DELETE` | `(name)` | Delete file and reclaim bitmap sectors |
| `4` | `SYS_FS_ENTRY` | `(idx, out_64b)` | Query directory entry `0..47` |
| `5` | `SYS_FS_INFO` | `(&used_sec, &files)` | Return total sectors & usage stats |
| `6` | `SYS_FS_BITMAP` | `(dst_512b)` | Copy 4096-sector allocation bitmap |
| `7` | `SYS_BUILD` | `(src_z, out_app)` | Run in-OS `zsc3.tool` + `zsasm2.tool` pipeline |
| `8` | `SYS_EXEC_NEXT` | `(app_name)` | Queue next `.app` to launch upon exit |
| `9` | `SYS_PROC_INFO` | `(pid, dst_116b)` | Copy live Kernel `struct PCB` (16 regs + PC + PTBR + PRIV + arena) |
| `10` | `SYS_PEEK_MEM` | `(addr, dst, len)` | Read kernel or user-arena physical memory for `zdb.app` |
| `11` | `SYS_WIN_INFO` | `(&w, &h)` | Query owning window dimensions & slot index (`PRIV_USER`) |
| `12` | `SYS_WIN_BLIT` | `(user_buf_va)` | Copy user virtual pixel buffer into window backbuffer & atomically flip |
| `13` | `SYS_TIME_MS` | `()` | Read monotonic timer ms without direct MMIO access |
| `14` | `SYS_RAND` | `()` | Read hardware PRNG without direct MMIO access |
| `15` | `SYS_PT_READ` | `(pid, vpn)` | Read raw 32-bit PTE for `(pid, vpn)` for `zdb.app` `[MMU]` view |

## 5. Binary Formats

- **ZeroFS (`zeroos.img`, 2 MB)**: Sector 0 = Superblock (`"ZFS1"`), Sector 1 = 512B allocation bitmap (4096 bits), Sectors 2..7 = 48 × 64B directory entries, Sectors 8..4095 = contiguous data blocks.
- **`.zspr` Sprite Format**: 16-byte header (`"ZSPR"`, `w`, `h`, `pal_n`) + `pal_n × 4` byte 32-bit RGB palette (index `0` = transparent) + `w × h` palette index bytes.
