# ZeroStack (ZS-32 v14.0 "HYPERION" / ZeroOS 26.0.0) 16-Core MT+JIT SMP, 512 MB RAM, 128 MB ZeroFS 2.0, `BLIT2D` Hardware 2D GPU, 1280×720 HD `AURA` Desktop, `VORTEX` 8-Core Fluid, `SYNAPSE` AI, `STRATA` SQL & `CHRONO` VCS Specification

## 1. Virtual Hardware Architecture (v10.0 Dual-Mode 640×400 Hi-Res + Blitter DMA + 16 MB RAM + 4 MB Disk + Dual-Core SMP + IEEE-754 FPU)

- **CPU**: Dual-Core **ZS-32 SMP** (`Core 0` BSP + `Core 1` AP), 32-bit little-endian RISC-like, fixed 32-bit instructions, **53 opcodes** including hardware `ECALL`, `ERET`, and **8 IEEE-754 Single-Precision Hardware FPU instructions (`Zfinx`-style GPR-resident floats: `OP_FADD=0x2D`..`OP_FLT=0x34`)**. Each core maintains private `R0..R15`, `PC`, `EPC`, `PTBR`, `MMU_EN`, `PRIV_MODE`, `TRAP_VEC`, `IRQ_VEC`, `FAULT_VEC`, and Timer IRQ counters, sharing **16 MB RAM**, **4 MB Disk (`8192 × 512 B` sectors)**, Dual-Mode Display (`320×200` / `640×400`), Hardware 2D Blitter DMA, 8 Hardware Atomic Spinlocks (`MMIO_LOCK0..7`), 4-Channel Polyphonic Audio + Oscilloscope, and Win32 Winsock2 UDP/TCP Virtual NICs.
- **Hardware IEEE-754 FPU Instructions (`0x2D..0x34`, R-type `rd, rs1, rs2`)**:
  - `0x2D (45) FADD` (`rd = f2u(u2f(rs1) + u2f(rs2))`), `0x2E (46) FSUB`, `0x2F (47) FMUL`, `0x30 (48) FDIV` (0 on div-by-zero)
  - `0x31 (49) FSQRT` (`rd = sqrtf(rs1)`, 0 for `<= 0`), `0x32 (50) ITOF` (`int32 -> float32`), `0x33 (51) FTOI` (`float32 -> int32`), `0x34 (52) FLT` (`rs1 < rs2 ? 1 : 0`)
  - Exposed in **ZLang 4.0 (`zsc3.z`)** as single-instruction zero-overhead intrinsics (`fadd`, `fsub`, `fmul`, `fdiv`, `fsqrt`, `itof`, `ftoi`, `flt`, `fneg`), native compile-time IEEE-754 float literals (`3.141593f`, `-0.5f`, `0.001f`), and 4-line sliding-window peephole stack-fusion & constant folding.
- **Registers**: `R0` (hardwired zero), `R1`–`R12` (GPR), `R13` (`FP`), `R14` (`SP`), `R15` (`LR`), `PC`
- **Privilege Modes**:
  - `PRIV_KERN (0)`: Direct physical memory access (`0x00000000`–`0x00FFFFFF`), full MMIO access, interrupt/MMU control.
  - `PRIV_USER (1)`: All instruction fetches and data loads/stores translate through the 4 KB hardware MMU page table pointed to by `MMIO_PTBR`. Access to unmapped pages, kernel RAM, VRAM, MMIO, or writes to Read-Only (`PTE_W=0`) `.text` pages raise a hardware Page/Protection Fault (`cause = 3`) jumping to `MMIO_FAULT_VEC` in `PRIV_KERN`.
- **Hardware 4 KB Single-Level Paging MMU (with W^X)**:
  - Covers the 4 MB user virtual address space (`VA 0x00000000`–`0x003FFFFF`) via a 4 KB aligned page table of 1024 × 32-bit PTEs (`VPN = VA >> 12`), mapping to any 4 KB frame in the 8 MB PMM physical pool (`PA 0x00400000`–`0x00BFFFFF`).
  - **PTE format**: `PA_base[31:12] | reserved[11:4] | COW[3] | U[2] | W[1] | V[0]`
    - `.text` pages (`0x080000 .. data_va - 4096`): `PTE_V | PTE_U` (`5`, Read-Only W^X, shared across `fork()` via `pmm_refcnt`)
    - `.data` / Demand-Paged Heap (`0x1C0000..0x23FFFF`: `0x1C0000..0x1FFFFF` 256 KB `WIN_CANVAS` + `0x200000..0x23FFFF` 256 KB scratch) / Lazy Stack (`0x300000..0x33FFFF`): `PTE_V | PTE_W | PTE_U` (`7`, Read-Write), or `PTE_V | PTE_U | PTE_COW` (`13`) when shared Copy-on-Write after `SYS_FORK`
    - Kernel (`0x000000..0x07FFFF`), VRAM (`0x380000..`), MMIO (`0x3F0000..`): `0` (Unmapped → Hardware Fault!)
- **Physical RAM**: **16 MB** byte-addressable (`0x00000000`–`0x00FFFFFF`)
  - `0x00000000`–`0x0007FFFF` (512 KB): ZeroOS 15.0 Microkernel + Preemptive MMU Scheduler + Hi-Res Compositor
  - `0x00080000`–`0x000BFFFF` (256 KB): Fullscreen App Slot (`.zexe` unpacked)
  - `0x000C0000`–`0x000FFFFF` (256 KB): In-OS Toolchain Slot (`zsc3.tool` / `zsasm2.tool` / `zld.tool`)
  - `0x00100000`–`0x0017FFFF` (512 KB): RAM-Pipe DMA Buffers A & B
  - `0x00180000`–`0x0018FFFF` ( 64 KB): ZeroFS 2.0 Cache, TCP/NIC DMA & Trap/Ctx Save (`0x182000`)
  - `0x00190000`–`0x00197FFF` ( 32 KB): 8 × 4 KB Hardware Page Tables (`PT[0..7]`) for 8 Concurrent User Processes
  - `0x001C0000`–`0x0023FFFF` (512 KB): Fullscreen App Heap / Compiler & Linker Scratch
  - `0x002C0000`–`0x002FE7FF` (256 KB): Legacy Mode 0 (`320×200×32bpp`) Backbuffer
  - `0x00300000`–`0x0037FFFF` (512 KB): Kernel/App/Tool/IRQ/Trap Stacks
  - `0x00380000`–`0x003BE7FF` (256 KB): Legacy Mode 0 (`320×200×32bpp`) VRAM (`0x00RRGGBB`)
  - `0x003F0000`–`0x003FFFFF` ( 64 KB): MMIO Hardware Registers (Kernel-only under MMU)
  - `0x00400000`–`0x00BFFFFF` (  8 MB): **Dynamic 2048-Frame Physical Page Frame Manager (PMM) Pool (`2048 × 4 KB`, Hardware Demand Paging & COW)**
    - At spawn, user processes allocate ONLY `.text` (RO W^X `PTE_W=0`), `.data` (RW), and 1 initial Stack page (`0x0033F000`).
    - Heap (`VA 0x001C0000..0x0023FFFF`, 128 pages) and lower Stack (`VA 0x00300000..0x0033EFFF`, 63 pages) start unmapped (`PTE_V=0`) and fault-in transparently on Hardware Page Fault (`cause=3`), restarting the exact faulting `EPC` via `ERET`.
    - Process exit, `kill`, or fatal W^X/illegal fault walks the process's 1024 PTEs (`pmm_free_pt`) and reclaims all physical frames.
  - `0x00C00000`–`0x00CFFFFF` (  1 MB): **Hi-Res Mode 1 (`640×400×32bpp`) VRAM (`VRAM_HI_ADDR`)**
  - `0x00D00000`–`0x00DFFFFF` (  1 MB): **Hi-Res Mode 1 (`640×400×32bpp`) Backbuffer (`BACKBUF_HI_ADDR`)**
  - `0x00E00000`–`0x00FFFFFF` (  2 MB): **8 × 256 KB Window Backing Framebuffers (`WIN_FB_BASE`, paired with per-process user `WIN_CANVAS`)**

## 2. MMIO Register Map (`0x003F0000`)

| Address      | Name               | Access | Description |
|--------------|--------------------|--------|-------------|
| `0x003F0000` | `MMIO_KEY_STATE`   | R      | Held game key bitmask |
| `0x003F0004` | `MMIO_KEY_EVENT`   | R      | Pop game key press FIFO |
| `0x003F0008` | `MMIO_TIMER_MS`    | R      | Monotonic ms since boot |
| `0x003F000C` | `MMIO_FRAMES`      | R      | VSYNC frame count |
| `0x003F0010` | `MMIO_VSYNC`       | W      | Present VRAM & sync 60 Hz |
| `0x003F0014` | `MMIO_RAND`        | R      | 32-bit hardware xorshift PRNG |
| `0x003F0018` | `MMIO_MOUSE_X`     | R      | Mouse X (`0..disp_w-1`) |
| `0x003F001C` | `MMIO_MOUSE_Y`     | R      | Mouse Y (`0..disp_h-1`) |
| `0x003F0020` | `MMIO_SER_IN`      | R      | Serial / RAM-Pipe input byte (`-1` EOF) |
| `0x003F0024` | `MMIO_SER_OUT`     | W      | Serial / RAM-Pipe output byte |
| `0x003F0028` | `MMIO_DBG_OUT`     | W      | Debug stderr byte |
| `0x003F0030` | `MMIO_DISK_SEC`    | R/W    | Disk sector (`0..8191`, 4 MB disk) |
| `0x003F0034` | `MMIO_DISK_ADDR`   | R/W    | DMA RAM physical address |
| `0x003F0038` | `MMIO_DISK_CMD`    | W      | `1`=Read sector, `2`=Write sector |
| `0x003F0040` | `MMIO_AUD_FREQ`    | R/W    | Audio Channel 0 frequency Hz (0=mute) |
| `0x003F0044` | `MMIO_AUD_CTRL`    | R/W    | Channel 0: `[7:0]` vol, `[9:8]` wave (`0`=sq, `1`=saw, `2`=noise, `3`=triangle) |
| `0x003F0050` | `MMIO_EXIT`        | W      | Halt VM with exit code |
| `0x003F0054` | `MMIO_TRAP_VEC`    | R/W    | Hardware `ECALL` trap handler PC |
| `0x003F0058` | `MMIO_EPC`         | R/W    | Saved Exception / Interrupt PC |
| `0x003F005C` | `MMIO_IRQ_VEC`     | R/W    | Hardware Timer IRQ handler PC |
| `0x003F0060` | `MMIO_MOUSE_BTN`   | R      | Mouse buttons (`bit0`=Left, `bit1`=Right) |
| `0x003F0064` | `MMIO_CHAR_IN`     | R      | Pop ASCII/Nav key FIFO (`0x03`=Ctrl+C, `0x80..83`=Arrows, `0x85`=F5, `0x86`=Alt+Tab/F6) |
| `0x003F0068` | `MMIO_IRQ_EN`      | R/W    | Global Interrupt Enable (`0`/`1`) |
| `0x003F006C` | `MMIO_IRQ_PERIOD`  | R/W    | Timer IRQ period in CPU cycles (`0`=off) |
| `0x003F0070` | `MMIO_PIPE_MODE`   | R/W    | `bit0`=redirect `SER_IN`, `bit1`=redirect `SER_OUT` |
| `0x003F0074`–`88` | `MMIO_PIPE_*` | R/W    | RAM-Pipe DMA input/output registers |
| `0x003F008C` | `MMIO_IRQ_CAUSE`   | R      | Last trap/IRQ cause (`1`=Timer IRQ, `2`=ECALL, `3`=Page/Prot Fault) |
| `0x003F0090` | `MMIO_CYCLES_LO`   | R      | Low 32 bits of total CPU cycle counter |
| `0x003F0094` | `MMIO_PREV_IRQ_EN` | R      | Saved `irq_enable` prior to `ECALL` |
| `0x003F0098` | `MMIO_PTBR`        | R/W    | 4 KB aligned Page Table Base Physical Address |
| `0x003F009C` | `MMIO_MMU_EN`      | R/W    | Hardware MMU Enable (`0`=off, `1`=on for `PRIV_USER`) |
| `0x003F00A0` | `MMIO_NEXT_PRIV`   | R/W    | Privilege level loaded atomically on next `ERET` |
| `0x003F00A4` | `MMIO_FAULT_VEC`   | R/W    | Hardware Page/Protection Fault handler PC |
| `0x003F00A8` | `MMIO_FAULT_ADDR`  | R      | Faulting Virtual Address |
| `0x003F00AC` | `MMIO_CUR_PRIV`    | R      | Current CPU privilege (`0`=Kern, `1`=User) |
| `0x003F00B0` | `MMIO_PREV_PRIV`   | R      | Privilege level prior to last trap/IRQ/fault |
| `0x003F00B4` | `MMIO_XLAT_VA`     | R/W    | Hardware VA→PA lookup via per-core `MMIO_PTBR` (`-1` if unmapped/non-user) |
| `0x003F00B8` | `MMIO_CORE_ID`     | R      | Hardware core ID (`0` on Core 0 BSP, `1..3` on Symmetric AP Cores 1..3) |
| `0x003F00BC` | `MMIO_CPU1_ENTRY`  | R/W    | Core 1 cold-boot entry PC |
| `0x003F00C0` | `MMIO_CPU1_SP`     | R/W    | Core 1 cold-boot initial SP |
| `0x003F00C4` | `MMIO_CPU1_START`  | R/W    | W: `1`=cold-boot Core 1, `0`=pause in place, `2`=resume; R: active state |
| `0x003F00C8` | `MMIO_CPU1_CYC`    | R      | Core 1 cycle counter low 32 bits |
| `0x003F00CC` | `MMIO_CPU0_CYC`    | R      | Core 0 cycle counter low 32 bits |
| `0x003F00D0`–`EC` | `MMIO_LOCK0..7` | R/W  | 8 Hardware Test-And-Set Atomic Spinlocks (R: `1`=acquired/`0`=busy, W:`0`=unlock) |
| `0x003F0100` | `MMIO_NET_STATUS`  | R      | Virtual NIC status (`bit0`=link up, `bit1`=RX packet ready, `bit2`=UDP active) |
| `0x003F0104` | `MMIO_NET_ADDR`    | R/W    | Packet DMA RAM physical address |
| `0x003F0108` | `MMIO_NET_LEN`     | R/W    | Packet length in bytes (max 512 B) |
| `0x003F010C` | `MMIO_NET_CMD`     | W      | `1`=TX DMA packet (`UDP` or loopback), `2`=RX dequeue into DMA RAM |
| `0x003F0110` | `MMIO_NET_PORT`    | R      | Bound local UDP port (`0`=internal loopback) |
| `0x003F0114` | `MMIO_NET_PEER`    | R/W    | Target peer UDP port on `127.0.0.1` |
| `0x003F0120` | `MMIO_TCP_STATUS`  | R      | Virtual TCP listener status (`bit0`=listening, `bit1`=client connected, `bit2`=RX bytes ready) |
| `0x003F0124` | `MMIO_TCP_ADDR`    | R/W    | TCP DMA RAM physical address |
| `0x003F0128` | `MMIO_TCP_LEN`     | R/W    | TCP byte count (max 4096 B; `-1` on peer EOF/closed) |
| `0x003F012C` | `MMIO_TCP_CMD`     | W      | `1`=LISTEN, `2`=POLL/ACCEPT, `3`=RECV, `4`=SEND, `5`=CLOSE_CLIENT |
| `0x003F0130` | `MMIO_TCP_PORT`    | R/W    | TCP listen port on `127.0.0.1` (initialized from `--http-port` or set by guest) |
| `0x003F0140`–`54` | `MMIO_AUD1..3_*` | R/W  | Audio Channels 1–3 (`FREQ`/`CTRL` pairs, mixed into 4-voice polyphonic PCM) |
| `0x003F0158` | `MMIO_AUD_WAVE_IDX`| R/W    | W: select mixed oscilloscope sample index `0..63`; R: 8-bit unsigned PCM (`128`=0) |
| `0x003F0160` | `MMIO_DISP_MODE`   | R/W    | Hardware display mode (`0`=`320×200` @ `0x380000`, `1`=`640×400` @ `0xC00000`) |
| `0x003F0164` | `MMIO_DISP_W`      | R      | Active display width (`320` or `640`) |
| `0x003F0168` | `MMIO_DISP_H`      | R      | Active display height (`200` or `400`) |
| `0x003F016C` | `MMIO_RAM_MB`      | R      | Physical RAM size in MB (`16`) |
| `0x003F0170`–`7C` | `MMIO_BLIT_*` | R/W    | Hardware 2D Blitter DMA (`DST`, `SRC`/fill-val, `CNT` 32-bit words, `CMD`: `1=FILL32`, `2=COPY32`, `3=ALPHA_FILL32` `(alpha<<24)\|RGB`) |
| `0x003F0180` | `MMIO_TCPC_STATUS` | R      | Outbound TCP Client status (`bit0`=connected, `bit2`=RX bytes ready, `bit3`=connect error) |
| `0x003F0184` | `MMIO_TCPC_ADDR`   | R/W    | TCP Client DMA RAM physical address |
| `0x003F0188` | `MMIO_TCPC_LEN`    | R/W    | TCP Client TX/RX byte count (max 4096 B; `-1` on EOF/error) |
| `0x003F018C` | `MMIO_TCPC_CMD`    | W      | `1`=CONNECT (400 ms non-blocking timeout), `2`=SEND, `3`=RECV, `4`=CLOSE |
| `0x003F0190` | `MMIO_TCPC_PORT`   | R/W    | Remote TCP port (default `8080`) |
| `0x003F0194` | `MMIO_TCPC_IP`     | R/W    | Remote IPv4 address big-endian (`0x7F000001` = `127.0.0.1`) |
| `0x003F01A0` | `MMIO_NUM_CORES`   | R      | Installed CPU core count (`4` on ZS-32 v11.0 Quad-Core SMP) |
| `0x003F01A4` | `MMIO_SMP_SEL`     | R/W    | Selected AP core index (`1..3`) for SMP control registers |
| `0x003F01A8` | `MMIO_SMP_ENTRY`   | R/W    | Cold-boot entry PC for selected AP core (`1..3`) |
| `0x003F01AC` | `MMIO_SMP_SP`      | R/W    | Initial stack pointer for selected AP core (`1..3`) |
| `0x003F01C0` | `MMIO_DBG_BP`      | R/W    | Per-core Hardware Instruction Breakpoint VA (`0`=off; traps `PRIV_USER` with `cause=6`) |
| `0x003F01C4` | `MMIO_DBG_STEP`    | R/W    | Per-core Hardware Single-Step (`bit0`=trap `cause=5` after 1 user inst; `bit1`=skip BP once) |
| `0x003F01B0` | `MMIO_SMP_START`   | R/W    | W: `1`=cold boot, `0`=pause, `2`=resume selected AP; R: 4-bit active core mask (`0xF`) |
| `0x003F01B4` | `MMIO_CPU2_CYC`    | R      | Core 2 cycle counter low 32 bits |
| `0x003F01B8` | `MMIO_CPU3_CYC`    | R      | Core 3 cycle counter low 32 bits |

## 3. ZeroOS 20.0 Syscall ABI (`ECALL`)

Arguments in `R1=num, R2=a1, R3=a2, R4=a3, R5=a4`; return value in `R1`. All user pointers are safely translated page-by-page via `MMIO_XLAT_VA`.

| Syscall # | Name | Arguments | Description |
|-----------|------|-----------|-------------|
| `0` | `SYS_EXIT` | `(code)` | Exit user process (kills PID & schedules next for `PRIV_USER`, or returns from fullscreen app) |
| `1` | `SYS_FS_READ` | `(path, dst, max)` | Read ZeroFS 2.0 file via direct + indirect blocks |
| `2` | `SYS_FS_WRITE` | `(path, src, len, flags)` | Create/overwrite file on ZeroFS 2.0 |
| `3` | `SYS_FS_DELETE` | `(path)` | Delete file/empty dir and reclaim direct + indirect blocks |
| `4` | `SYS_FS_ENTRY` | `(idx, out_64b)` | Query inode `idx+1` canonical path, flags, size, block count |
| `5` | `SYS_FS_INFO` | `(&used_sec, &inodes)` | Return total capacity & usage stats |
| `6` | `SYS_FS_BITMAP` | `(dst_512b)` | Copy 2048-block allocation bitmap |
| `7` | `SYS_BUILD` | `(src_z, out_app)` | Run in-OS `zsc3.tool` + `zsasm2.tool` pipeline |
| `8` | `SYS_EXEC_NEXT` | `(app_path)` | Queue next `.app` to launch upon exit |
| `9` | `SYS_PROC_INFO` | `(pid, dst_116b)` | Copy live Kernel `struct PCB` (16 regs + PC + PTBR + PRIV + arena) |
| `10` | `SYS_PEEK_MEM` | `(addr, dst, len)` | Read kernel or user-arena physical memory for `zdb.app` |
| `11` | `SYS_WIN_INFO` | `(&w, &h)` | Query owning window dimensions & slot index (`PRIV_USER`) |
| `12` | `SYS_WIN_BLIT` | `(user_buf_va)` | Copy user virtual pixel buffer into window backbuffer & atomically flip |
| `13` | `SYS_TIME_MS` | `()` | Read monotonic timer ms without direct MMIO access |
| `14` | `SYS_RAND` | `()` | Read hardware PRNG without direct MMIO access |
| `15` | `SYS_PT_READ` | `(pid, vpn)` | Read raw 32-bit PTE for `(pid, vpn)` |
| `16` | `SYS_WIN_POLL` | `(out_ev_16b)` | Poll window-local `{ mx, my, flags, key_ch }` (`bit0`=LMB, `bit1`=click, `bit3`=focused, `bit4`=resized auto-synced by `wg_poll`) |
| `17` | `SYS_IPC_SEND` | `(dst_pid, tag, data, len)` | Send up to 24 B IPC message (`dst_pid=-1` broadcasts to all active processes) |
| `18` | `SYS_IPC_RECV` | `(out_hdr_12b, out_data_24b)` | Non-blocking dequeue `{ src_pid, tag, len }` + payload from process mailbox |
| `19` | `SYS_SYS_STATS`| `(out_24b)` | Query `{ total_irqs, total_faults, total_ipcs, cpu0_cyc, cpu1_cyc, cpu1_active }` |
| `20` | `SYS_SPAWN`    | `(app_or_alias, title)` | Spawn external `.zexe` user app into MMU W^X window on Core 1 |
| `21` | `SYS_KILL`     | `(pid)` | Terminate active user process `pid` (`1..4`) |
| `22` | `SYS_FS_CMD`   | `(op, a1, a2, out_buf)` | ZeroFS 2.0 ops for User Shell (`1=pwd, 2=cd, 3=mkdir, 4=rmdir, 5=dir_at, 6=stat, 7=cp`) |
| `23` | `SYS_NET_SEND` | `(type, seq, data, len)` | Encapsulate `ZNET` header + 16-bit checksum and TX over Virtual NIC |
| `24` | `SYS_NET_RECV` | `(out_hdr_16b, out_pay, max)` | Non-blocking RX dequeue, verify `ZNET` magic & checksum, copy header + payload |
| `25` | `SYS_NET_INFO` | `(out_16b)` | Query `{ link_up, local_port, peer_port, (rx_cnt<<16)|tx_cnt }` |
| `26` | `SYS_PMM_INFO` | `(out_16b, opt_bm_256b)` | Query `{ total_frames(2048), free_frames, used_frames, total_dp_faults }` + optional live 2048-bit PMM bitmap |
| `27` | `SYS_FORK`     | `()` | Hardware Copy-on-Write process clone (`child_pid` in parent, `0` in child); shares all pages via `pmm_refcnt` & `PTE_COW` |
| `28` | `SYS_GETPID`   | `()` | Return caller's active PID (`1..4`) |
| `29` | `SYS_COW_STATS`| `(out_16b)` | Query `{ total_forks, total_cow_faults, shared_frames_now, pmm_used }` |
| `30` | `SYS_EXEC`     | `(app_path, arg0)` | Replace current user process image in-place with new `.zexe` (frees old PMM/COW pages, sets `EPC=0x00080000`, `LR=0`, `SP=0x0033FFF0`) |
| `31` | `SYS_WAITPID`  | `(pid_or_neg1, out_status)` | Reap `ZOMBIE (state=2)` child process & copy exit code (`>0`=reaped PID, `0`=still running, `-1`=no child) |
| `32` | `SYS_PIPE`     | `()` | Allocate kernel 512 B anonymous ring-buffer pipe (`0..3`) |
| `33` | `SYS_PIPE_WRITE`| `(id, src, len)` | Write bytes into kernel pipe ring buffer |
| `34` | `SYS_PIPE_READ`| `(id, dst, max)` | Read bytes from kernel pipe (`>0`=bytes, `0`=empty/open, `-1`=EOF) |
| `35` | `SYS_PIPE_CLOSE`| `(id, is_write)` | Close write (`1`) or read (`0`) end of kernel pipe |
| `36` | `SYS_GETARG`   | `()` | Retrieve `arg0` passed via `SYS_EXEC` |
| `37` | `SYS_TCP_LISTEN`| `(default_port)` | Bind Virtual TCP listener on `127.0.0.1` (honoring `--http-port` if set), return bound port |
| `38` | `SYS_TCP_POLL` | `()` | Accept pending client & return `MMIO_TCP_STATUS` bitmask |
| `39` | `SYS_TCP_RECV` | `(dst, max_len)` | Non-blocking TCP receive up to 2048 B (`>0`=bytes, `0`=would-block, `-1`=EOF) |
| `40` | `SYS_TCP_SEND` | `(src, len)` | Transmit up to 4096 B over active TCP client socket |
| `41` | `SYS_TCP_CLOSE`| `()` | Gracefully shutdown & close active TCP client socket |
| `42` | `SYS_AUDIO_CH` | `(ch, freq, ctrl)` | Control polyphonic audio voice `ch` (`0..3`), or `-1` to mute all 4 voices |
| `43` | `SYS_AUDIO_SCOPE`| `(dst_64b)` | Copy live 64-byte mixed hardware PCM oscilloscope waveform into user buffer |
| `44` | `SYS_FB_ROW`   | `(y, dst_bgr)` | Pack active VRAM scanline `y` as 24-bit BGR (`1920 B` for `640×400` or `960 B` for `320×200`) for `/screen.bmp` |
| `45` | `SYS_INPUT_INJ`| `(kind, a, b, c)` | ZeroVNC remote input injection (`1`=click `(x,y,btn)`, `2`=move `(x,y)`, `3`=keystroke `ch` to focused window) |
| `46` | `SYS_SHM_MAP`  | `(shm_id)` | Map 16 KB (`4 × 4 KB` PMM frames) shared memory segment `0..3` RW into `VA 0x00280000 + (id<<14)` (zero-copy across W^X processes) |
| `47` | `SYS_SHM_INFO` | `(shm_id, out_16b)` | Query `{ phys_base_pa, attach_cnt, pages(4), active }` for shared memory segment `0..3` |
| `48` | `SYS_DISP_INFO`| `(out_16b)` | Query `{ disp_w, disp_h, ram_mb, pmm_total }` (`{ 640, 400, 16, 2048 }` on ZeroOS 16.0 Desktop) |
| `49` | `SYS_CLIP_SET` | `(src_va, len)` | Copy up to 255 bytes into the global cross-window kernel clipboard (returns stored byte count) |
| `50` | `SYS_CLIP_GET` | `(dst_va, max_len)` | Copy global clipboard string + NUL terminator into user buffer (returns copied byte count) |
| `51` | `SYS_TCPC_CONNECT` | `(ip_be, port)` | Connect outbound TCP Client socket to `ip_be` (`0` = `127.0.0.1`) & `port` (`0` = OK, `-1` = err) |
| `52` | `SYS_TCPC_SEND` | `(src_va, len)` | Send up to 4096 bytes over active outbound TCP Client connection |
| `53` | `SYS_TCPC_RECV` | `(dst_va, max_len)` | Non-blocking receive up to 4096 bytes (`>0`=bytes, `0`=would-block, `-1`=EOF) |
| `54` | `SYS_TCPC_CLOSE` | `()` | Shutdown & close active outbound TCP Client socket |
| `55` | `SYS_THREAD_CREATE`| `(stack_top)` | Spawn shared-`PTBR` user thread on Core 1 with private demand-paged stack (`FP`-chain relocated); returns `tid` to caller, `0` to new thread |
| `56` | `SYS_THREAD_JOIN` | `(tid, out_code)` | Reap `ZOMBIE` worker thread `tid` & copy exit code (`>0`=reaped, `0`=running, `-1`=invalid) |
| `57` | `SYS_MUTEX_LOCK` | `(mid)` | Non-blocking kernel-synchronized try-lock on mutex `0..7` (`1`=acquired, `0`=busy; `os_mutex_lock` spins cooperatively) |
| `58` | `SYS_MUTEX_UNLOCK`| `(mid)` | Release mutex `0..7` owned by caller (auto-released on thread exit/kill) |
| `59` | `SYS_THEME_CFG` | `(op, theme, grid, bws)` | Live desktop theme/wallpaper/boot-WS config (`op=0` query, `op=1` live preview, `op=2` set & persist `/home/sys.cfg`); returns `theme \| (grid<<8) \| (bws<<16)` |
| `60` | `SYS_SMP_INFO` | `(out_80b)` | Quad-Core SMP telemetry (`20 × u32`: `num_cores`, `active_mask`, `cyc[0..3]`, `cur_pid[0..3]`, `proc_last_core[0..8]`, `total_irqs`) |
| `61` | `SYS_SIGNAL` | `(sig, action)` | Register POSIX signal action (`SIGINT=2`, `SIGUSR1=10`, `SIGTERM=15`; `0=DFL`, `1=IGN`, `2=CATCH`) or `sig=0` to atomically poll & clear pending signal bitmask |
| `62` | `SYS_KILL_SIG` | `(pid, sig)` | Deliver POSIX signal (`SIGKILL=9` uncatchable kill; `SIGINT`/`SIGTERM` default kill unless caught; `Ctrl+C` (`0x03`) delivers `SIGINT` to focused window) |
| `63` | `SYS_ZSO_MAP` | `(out_16b, lib_id)` | Multi-library zero-copy RO W^X mapper (`lib_id=0`: `/lib/libzero.zso` @ `0x002A0000`; `lib_id=1`: `/lib/libgl.zso` @ `0x002B0000`, up to 64 KB/slot with shared PMM frames & refcount) |
| `64` | `SYS_AUTH` | `(op, a1, a2)` | ZeroAuth multi-user security (`0=GETUID`, `1=SU(uid,pw)` SHA-256 verified against `/etc/passwd`, `2=PASSWD(old,new)`, `3=LOCK` screen) |
| `65` | `SYS_CHMOD` | `(path, mode, uid)` | Set ZeroFS 2.0 Inode `+60` UNIX 9-bit `rwx` mode (`0000..0777`) and optional owner `uid` (enforced by kernel on `READ/WRITE/DELETE`, returns `-2 / EACCES` on violation) |
| `66` | `SYS_FS_PERM` | `(path, out_8b)` | Query `{ uid, mode }` UNIX ownership and permission bits for `path` |
| `67` | `SYS_PTRACE` | `(op, pid, a1, a2)` | Hardware-assisted symbolic debugger (`1=ATTACH`, `2=STOP`, `3=STEP` 1-inst HW trap, `4=CONT`, `5=GETREGS+BT`, `6=PEEK` 32B via target PTBR, `7=SETBP`, `8=DETACH`, `9=LAST_CRASH` post-mortem) |

## 4. Binary & Protocol Formats

- **`ZNET` Packet Frame (`kernel/zeroos.z`, max 496 B)**:
  - 16-byte Header: `magic=0x54454E5A ("ZNET")`, `type` (`1=PING, 2=PONG, 3=CHAT, 4=FILE_PUT, 5=FILE_ACK`), `seq`, `(checksum16 << 16) | payload_len` + verified payload (`0..480 B`).
  - `FILE_PUT` payload layout: `char filename[24]` (NUL-terminated) + raw file bytes (auto-saved to `/home/<filename>` by `wnet.app`).

- **`.zexe` Executable (`zld.z`)**:
  - 32-byte Header: `magic=0x4558455A ("ZEXE")`, `version=1`, `load_va`, `entry_va`, `text_size`, `data_va` (4 KB aligned), `data_size`, `sym_count`
  - Payload: `.text` (`text_size` B, mapped RO `PTE_W=0`) + `.data` (`data_size` B, mapped RW) + Symbol Table (`sym_count × 24 B`: `{ uint32_t addr; char name[20]; }`)
- **ZeroFS 2.0 (`zeroos.img`, 4 MB = 4096 × 1 KB Blocks)**:
  - Sector 0 = Superblock (`"ZFS2"`), Sector 1 = 512 B Block Allocation Bitmap (4096 bits), Sectors 2..17 = Inode Table (128 × 64 B Inodes: `flags`, `size`, `parent_ino`, `nblocks`, `direct[10]`, `indirect`), Blocks 10..4095 = non-contiguous 1 KB data, directory (32 × 32 B entries/block), and single-indirect blocks.
- **`.zspr` Sprite Format**:
  - 16-byte header (`"ZSPR"`, `w`, `h`, `pal_n`) + `pal_n × 4` byte 32-bit RGB palette (index `0` = transparent) + `w × h` palette index bytes.
- **`.zmod` ZeroSynth 4-Track Module Format (`72 B`)**:
  - 8-byte header (`magic=0x444F4D5A ("ZMOD")`, `bpm`, `playing`, `mute_mask`, `tracks=4`) + 64-byte `4 × 16` step-activation matrix (`/assets/cyber.zmod`).
- **`.zlz` Native LZ77 Compressed Archive Format (`sdk/lz77.z`)**:
  - 12-byte header (`magic=0x315A4C5A ("ZLZ1")`, `orig_len`, `crc16`) + 8-token flag-byte stream (`bit=0`: literal byte; `bit=1`: 2-byte `{ dist[7:0], (dist[11:8]<<4)|(len-3) }` sliding-window match, distance `1..1024`, length `3..18`, supports RLE overlap).
- **Persistent Desktop Configuration & Boot Autostart (`ZeroOS 18.0`)**:
  - `/home/sys.cfg`: key-value text persisted across cold reboots (`theme=0..2` = Cyber Blue / Matrix Green / Synthwave Purple; `grid=0..2` = Blueprint Grid / Matrix Dots / Retro Horizon; `ws=0..1` = Boot Workspace WS1 / WS2).
  - `/home/init.sh`: UNIX-style boot script parsed & executed on Core 0 cold boot (`#` comments, `ws <1|2>`, `theme <0..2>`, `grid <0..2>`, `spawn <alias_or_path>`, `toast <msg>`), editable via `SETTINGS [USR]` (`/bin/zsettings.app`) or `ZIDE 4.0`.
- **`.zso` Multi-Library Zero-Copy System Shared Libraries (`ZeroOS 20.0–22.0`, up to 4 × 64 KB slots `0x002A0000..0x002DFFFF` RO)**:
  - **Slot 0 (`/lib/libzero.zso` @ `0x002A0000`, `9.4 KB`)**: 8-byte Header (`magic=0x4F535A01`, `export_count=9`) + PLT `JMP` slots `0..8`: `zso_version`, `zso_crc16`, `zso_fnv1a`, `zso_lz77_compress`, `zso_lz77_decompress`, `zso_lerp_rgb`, `zso_draw_grad_rect`, `zso_draw_zspr`, **`zso_sha256` (FIPS 180-4 SHA-256)**.
  - **Slot 1 (`/lib/libgl.zso` @ `0x002B0000`, `12.7 KB`)**: 8-byte Header (`magic=0x4F535A01`, `export_count=10`) + PLT `JMP` slots `0..9`: `gl_version` (`21.0`), `gl_init`, `gl_clear`, `gl_mat4_identity`, `gl_mat4_mul`, `gl_mat4_rot_y`, `gl_mat4_rot_x`, `gl_mat4_persp`, `gl_project_vtx`, `gl_draw_tri`.
- **ZeroAuth Multi-User Security & ZeroFS 2.0 UNIX `rwx` Permissions (`ZeroOS 22.0`)**:
  - Inode `+60` word: `0x80000000 | ((mode & 0x1FF) << 16) | (uid & 0xFFFF)` (`0`=root, `1000`=zero; legacy inodes default to `uid=0, 0755/0644`).
  - `/etc/passwd` stores salted FIPS 180-4 SHA-256 hex digests (`"zs22:<pw>"`), verified in-kernel for `su`, `passwd`, and the ZeroWM 2.0 Frosted-Glass Lock/Login Screen (`[LCK]`).
- **ZeroWM 2.0 Alpha-Composited Desktop (`ZeroOS 21.0–23.0`)**:
  - Uses hardware `MMIO_BLIT_CMD = 3` (`ALPHA_FILL32`) for translucent frosted taskbar, dock, `[OS23]` 21-app Start Menu, multi-layer soft window drop shadows, centered frosted `Alt+Tab` visual window switcher (`CH_ALTTAB = 0x86`), and top-right System Tray (live 4-Core mini CPU bars, clickable `[SND]`/`[MUT]` hardware audio mute toggle, `[LCK]` lock screen trigger, `NET` LED, live `MM:SS` uptime clock).
- **`STRATA` Embedded Relational SQL Engine & Studio (`ZeroOS 23.0`, `sdk/strata_db.z`, `/bin/strata.app`)**:
  - **Binary Table Format (`SDB1`, persisted at `/var/strata/<table>.sdb`)**: 16-byte header (`magic=0x31424453 ("SDB1")`, `ncols`, `nrows`, `row_stride`) + `ncols × 20 B` column descriptors (`name[16]`, `type`: `1=INT`, `2=TEXT`) + fixed-stride row pages (`INT` = 4-byte little-endian int32, `TEXT` = 24-byte NUL-terminated string, up to 6 cols × 64 rows per table).
  - **SQL Dialect**: `CREATE TABLE`, `INSERT INTO`, `SELECT (* | cols | COUNT(*) | SUM(c) | AVG(c)) FROM t [WHERE col op val] [ORDER BY col ASC|DESC] [LIMIT n]`, `UPDATE t SET c=v [WHERE ...]`, `DELETE FROM t [WHERE ...]`, `TABLES`.
  - **HTTP SQL Endpoint (`apps/win_apps/win_httpd.z`)**: `GET /api/sql?q=<url_encoded_sql>` executes live queries against `/var/strata/*.sdb` and returns structured JSON (`ok`, `op`, `cols`, `rows`, `agg`, `msg`).
- **`CHRONO` Content-Addressed SHA-256 + LZ77 Version Control (`ZeroOS 23.0`, `sdk/chrono_vcs.z`)**:
  - **Repository Layout (`/var/chrono/`)**:
    - `/var/chrono/head`: 8-char uppercase SHA-256 commit ID of current `HEAD` (or `NONE`).
    - `/var/chrono/stage`: newline-separated tracked file paths (`chrono add <path>`).
    - `/var/chrono/log`: immutable newline-separated commit records `<commit8> <parent8> <blob8> <path> <message>`.
    - `/var/chrono/o_<blob8>`: LZ77-compressed (via `/lib/libzero.zso` `zso_lz77_compress`) file blob addressed by the first 8 hex chars of its FIPS 180-4 SHA-256 digest (`zso_sha256`).
  - **Integrity & Time-Travel**: `chrono diff` decompresses the `HEAD` blob and computes line-by-line additions/deletions against the working tree; `chrono rewind <commit8>` (alias `checkout`) decompresses the historical blob, re-verifies its SHA-256 prefix against `<blob8>`, and restores the working file atomically.
- **`SYNAPSE` Multi-Core IEEE-754 FPU Neural Network Engine & AI Lab (`ZeroOS 24.0`, `sdk/synapse_nn.z`, `/bin/synapse.app`)**:
  - **Binary Model Format (`SYN1`, persisted at `/var/synapse/*.syn`)**: 36-byte header (`magic=0x314E5953 ("SYN1")`, `mode`, `n_in`, `n_h1`, `n_h2`, `n_out`, `epochs`, `loss_milli`, `acc_pct`) + `n_params × 4 B` raw IEEE-754 float32 weights + 4-byte integrity checksum (`digit.syn` = `7,280 B`, `spiral.syn` = `672 B`).
  - **3-Core Data-Parallel Training & Inference**: Disjoint gradient accumulators (`SYN_G0..SYN_G2`) in Demand-Paged User Heap (`0x00200000..0x0020FFFF`) allow Cores 1, 2 & 3 to run lock-free parallel backpropagation & 2D decision boundary heatmaps (`64-24-10` handwritten digits + `2-12-8-2` Twin Spiral/Rings/XOR) with clean-room hardware FPU `exp`/`tanh`/`ln`/`Softmax` & Momentum SGD.
- **ZS-32 v13.0 Hardware Generation & `AURA` 1280×720 HD Desktop (`ZeroOS 25.0.0`)**:
  - **64 MB Physical RAM & 32 MB PMM**: `0x01000000..0x013FFFFF` Mode 2 HD VRAM (`1280×720×32bpp`), `0x01400000..0x017FFFFF` HD Backbuffer, `0x01800000..0x01FFFFFF` 8 × 1 MB HD Window Framebuffers (`WIN_HD_CANVAS` demand-paged at `VA 0x00100000..0x001BFFFF`, 768 KB), `0x02000000..0x03FFFFFF` 8,192-frame PMM pool.
  - **Octa-Core Symmetric SMP (`Core 0..7`)**: `MMIO_NUM_CORES=8`, `MMIO_CPU4_CYC..MMIO_CPU7_CYC` (`0x003F01D0..DC`), `MMIO_BLIT_AUX` (`0x003F01C8`, `CMD=4` horizontal RGB gradient DMA), `MMIO_BOOT_DISP` (`0x003F01CC`: `2` in GUI/`--hd`, `1` in legacy `--headless`).
  - **16 MB ZeroFS 2.0**: `16,384 × 1 KB` blocks (`32,768` sectors), `512` inodes (metadata cached at `0x00400000..0x00408FFF`, `FS_DATA_START = 36`).
  - **`AURA` Glassmorphic Desktop (`sdk/aura_ui.z`)**: True mixed-case bitmap font (`A-Z` + `a-z`), crisp 8×16 tall header font (`gfx_text16` / `wg_text16`), 16 procedural 16×16 pixel-art icons (including `ICO_FLUID`), 10-card Smart Sidebar Dock, 4-column Categorized Application Launcher (`796×512`), global hover tooltips, `[<]`/`[>]` half-screen window tiling (`560×336`), `MMIO_MOUSE_WHEEL (0x003F01E0)` (`CH_WHEEL_UP = 0x87`, `CH_WHEEL_DN = 0x88`), and adaptive HD full-word UIs across flagship apps (`System Monitor`, `SYNAPSE`, `STRATA`, `Terminal`, `VORTEX`, `Code IDE 4.5`, `Files`, `Web Browser`, `ZeroGL 3D`, `Settings`).
- **`VORTEX` Multi-Core IEEE-754 FPU Navier-Stokes Fluid & Elastic Particle Sandbox (`ZeroOS 25.1.0–26.0.0`, `apps/win_apps/win_vortex.z`, `/bin/vortex.app`)**:
  - **8-Core Row-Striped Eulerian Solver (`64×48` float32 Grid, 180 KB Demand-Paged Heap `0x00200000..0x0022CFFF`)**: Parallel curl/vorticity confinement, divergence, 6-iteration Jacobi pressure Poisson projection with solid-obstacle Neumann boundaries, divergence-free velocity projection, semi-Lagrangian bilinear advection of `(u, v, r, g, b)`, and 48 fluid-coupled elastic particles with wall & pairwise collisions.
  - **Live Visualizations & Tools**: `Dye`, `Velocity`, `Curl` (Vorticity), `Press` (Pressure), interactive `Stir` / `Wall` painting, `Emitter` (Kármán vortex cylinder tunnel), `Parts`, `Grav`, `Reset`.
- **ZS-32 v14.0 "HYPERION" Hardware & Execution Engine (`ZeroOS 26.0.0`, `vm/zsvm.c`, `vm/zs32_jit.h`, `kernel/boot.s`, `kernel/zeroos.z`)**:
  - **16-Core Symmetric SMP (`Core 0..15`, `MAX_PROCS = 17`, `MAX_WINS = 12`)**: True multi-threaded host SMP (`--mt`, default in GUI mode; 1 Win32 thread per AP core `1..15`, hardware `__atomic_exchange_n` spinlocks, `MMIO_CORE_IDLE = 0x003F01E4` zero-spin sleep, `MMIO_CPU_CYC_VAL = 0x003F01E8` indexed cycle telemetry). Deterministic single-thread `--st` preserved by default in `--headless` mode for 100% legacy test stability.
  - **Clean-Room x86-64 + SSE2 Basic-Block Dynamic JIT (`vm/zs32_jit.h`) & Direct Software TLB**: Per-core lock-free 2 MB RWX code cache + 1024-entry `tlb_r`/`tlb_w` arrays translating ALU, loads/stores, branches, and all 8 IEEE-754 FPU opcodes directly to native x86-64 + SSE2 (`--no-jit` toggleable, page-granular `jit_exec_page` coherency).
  - **512 MB Physical RAM & 128 MB ZeroFS 2.0**: `0x01800000..0x02FFFFFF` 12 × 2 MB HD Window Framebuffers; `0x04000000..0x1FFFFFFF` **448 MB / 114,688-frame PMM** (bitmap @ `0x00500000`, refcnt @ `0x00510000`, AP4..15 stacks @ `0x00600000+`); **128 MB ZeroFS 2.0** (`131,072 × 1 KB` blocks, `2,048` inodes, metadata @ `0x00400000..0x00423FFF`, `FS_DATA_START = 148`, smart sparse-trimmed host disk save `>= 4 MB`).
  - **16-Channel Lock-Free Hardware 2D GPU (`BLIT2D`)**: Per-core DMA channels (`MMIO_GPU_W/H/DST_STRIDE/SRC_STRIDE` `0x003F01F0..FC`, `MMIO_BLIT_CMD = 5..10`: 2D fill, 2D alpha blend, 2D strided window copy, 2D vertical/horizontal gradient, 2D blueprint grid) + DMA `hw_blit_copy` in kernel `copy_from_user`/`copy_to_user`.
