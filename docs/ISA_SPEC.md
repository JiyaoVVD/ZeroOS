# ZeroStack (ZS-32) Architecture, ISA & ZeroOS Syscall Specification

## 1. Virtual Hardware Architecture (v2.0)

- **CPU**: ZS-32 (32-bit little-endian RISC-like, fixed 32-bit instructions, 43 opcodes including hardware `ECALL`)
- **Registers**: `R0` (hardwired zero), `R1`–`R12` (GPR), `R13` (`FP`), `R14` (`SP`), `R15` (`LR`), `PC`
- **RAM**: 4 MB flat byte-addressable (`0x00000000` – `0x003FFFFF`)
  - `0x00000000` – `0x0007FFFF` (512 KB): ZeroOS Kernel + Desktop + Terminal
  - `0x00080000` – `0x000BFFFF` (256 KB): User App Slot (`.app`)
  - `0x000C0000` – `0x000FFFFF` (256 KB): In-OS Toolchain Slot (`zsc2.tool` / `zsasm2.tool`)
  - `0x00100000` – `0x0017FFFF` (512 KB): RAM-Pipe DMA Buffers A & B
  - `0x00180000` – `0x001BFFFF` (256 KB): Kernel ZeroFS Cache & Trap Context Save
  - `0x001C0000` – `0x002BFFFF` (1 MB): User Heap / Compiler Scratch
  - `0x002C0000` – `0x002FE7FF` (256 KB): Double-Buffer Backbuffer
  - `0x00300000` – `0x0037FFFF` (512 KB): User / Tool / Kernel Stacks
  - `0x00380000` – `0x003BE7FF` (256 KB): 320×200×32bpp VRAM (`0x00RRGGBB`)
  - `0x003F0000` – `0x003FFFFF` (64 KB): MMIO Hardware Registers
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
| `0x003F0034` | `MMIO_DISK_ADDR`   | R/W    | DMA RAM address |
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
| `0x003F008C` | `MMIO_IRQ_CAUSE`   | R      | Last trap/IRQ cause (`1`=Timer IRQ, `2`=ECALL) |
| `0x003F0090` | `MMIO_CYCLES_LO`   | R      | Low 32 bits of total CPU cycle counter |
| `0x003F0094` | `MMIO_PREV_IRQ_EN` | R      | Saved `irq_enable` prior to `ECALL` |

## 3. Instruction Encoding (32-bit Little-Endian)

- **R-type**: `op[31:26] | rd[25:22] | rs1[21:18] | rs2[17:14] | 0[13:0]`
- **I-type / B-type**: `op[31:26] | rd[25:22] | rs1[21:18] | 0[17:14] | imm14[13:0]`
- **U-type**: `op[31:26] | rd[25:22] | 0[21:18] | uimm18[17:0]` (`rd = uimm18 << 14`)
- **J-type**: `op[31:26] | rd[25:22] | simm22[21:0]` (`rd = PC+4; PC += simm22 << 2`)
- **Opcode `0x2B` (`ECALL`)**: `prev_irq_en = irq_enable; irq_enable = 0; LR = PC + 4; PC = MMIO_TRAP_VEC`
- **Opcode `0x2C` (`ERET`)**: `irq_enable = 1; PC = MMIO_EPC` (atomic interrupt/context-switch return)

## 4. ZeroOS Syscall ABI (`ECALL`)

Arguments in `R1=num, R2=a1, R3=a2, R4=a3, R5=a4`; return value in `R1`.

| Syscall # | Name | Arguments | Description |
|-----------|------|-----------|-------------|
| `0` | `SYS_EXIT` | `(code)` | Exit user app and return to ZeroOS |
| `1` | `SYS_FS_READ` | `(name, dst, max)` | Read ZeroFS file into RAM |
| `2` | `SYS_FS_WRITE` | `(name, src, len, flags)` | Create/overwrite file on ZeroFS |
| `3` | `SYS_FS_DELETE` | `(name)` | Delete file and reclaim bitmap sectors |
| `4` | `SYS_FS_ENTRY` | `(idx, out_64b)` | Query directory entry `0..47` |
| `5` | `SYS_FS_INFO` | `(&used_sec, &files)` | Return total sectors & usage stats |
| `6` | `SYS_FS_BITMAP` | `(dst_512b)` | Copy 4096-sector allocation bitmap |
| `7` | `SYS_BUILD` | `(src_z, out_app)` | Run in-OS `zsc3.tool` + `zsasm2.tool` pipeline |
| `8` | `SYS_EXEC_NEXT` | `(app_name)` | Queue next `.app` to launch upon exit |
| `9` | `SYS_PROC_INFO` | `(pid, dst_104b)` | Copy live Kernel `struct PCB` (16 regs + PC + ticks) |
| `10` | `SYS_PEEK_MEM` | `(addr, dst, len)` | Read kernel/user memory bytes for `zdb.app` |

## 5. Binary Formats

- **ZeroFS (`zeroos.img`, 2 MB)**: Sector 0 = Superblock (`"ZFS1"`), Sector 1 = 512B allocation bitmap (4096 bits), Sectors 2..7 = 48 × 64B directory entries, Sectors 8..4095 = contiguous data blocks.
- **`.zspr` Sprite Format**: 16-byte header (`"ZSPR"`, `w`, `h`, `pal_n`) + `pal_n × 4` byte 32-bit RGB palette (index `0` = transparent) + `w × h` palette index bytes.
