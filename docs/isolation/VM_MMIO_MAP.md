# ZS-32 v14.0 HYPERION Hardware & MMIO Specification (`/docs/VM_MMIO_MAP.md`)
# Read-Only Reference for Isolated ZeroOS Agent (Baseline: ZeroOS 26.0.0)

## 1. Physical Hardware Limits
- **CPU**: 16-Core Symmetric SMP (Core 0..15), 32-bit RISC (`R0..R15`), x86-64+SSE2 Basic-Block JIT
- **RAM**: 512 MB (`0x00000000 .. 0x1FFFFFFF`), 4 KB Hardware MMU/W^X Paging
- **Disk**: 128 MB block device (`131,072 x 1 KB` sectors via `MMIO_DISK_*`)
- **Display**:
  - Mode 0: `320x200` @ `0x00380000`
  - Mode 1: `640x400` @ `0x00C00000`
  - Mode 2: `1280x720x32bpp` HD @ `0x01000000` (backbuf `0x01400000`)
- **ISA**: 58 instructions (ALU, Mem, Branch, JAL/JALR, ECALL/ERET, 8 IEEE-754 scalar FPU ops + **HCR-003 5 128-bit SIMD SSE2 ops: `VADD4=0x35`, `VSUB4=0x36`, `VMUL4=0x37`, `VDOT4=0x38`, `VSCALE4=0x39` — ACTIVE**).

## 2. Existing MMIO Register Map (`0x003F0000 .. 0x003F01FC`)
- `0x003F0000..0x003F001C`: Keyboard state/event, `TIMER_MS`, `FRAMES`, `VSYNC`, `RAND`, `MOUSE_X/Y`
- `0x003F0020..0x003F0028`: Serial `SER_IN`, `SER_OUT`, `DBG_OUT`
- `0x003F0030..0x003F0038`: Disk DMA (`DISK_SEC`, `DISK_ADDR`, `DISK_CMD`)
- `0x003F0040..0x003F0044`: Audio Ch0 (`AUD_FREQ`, `AUD_CTRL`)
- `0x003F0050..0x003F006C`: `EXIT`, `TRAP_VEC`, `EPC`, `IRQ_VEC`, `MOUSE_BTN`, `CHAR_IN`, `IRQ_EN`, `IRQ_PERIOD`
- `0x003F0070..0x003F0088`: In-memory Pipe Redirect (`PIPE_MODE`, `PIPE_IN_*`, `PIPE_OUT_*`)
- `0x003F008C..0x003F00B4`: `IRQ_CAUSE`, `CYCLES_LO`, `PREV_IRQ_EN`, `PTBR`, `MMU_EN`, `NEXT_PRIV`, `FAULT_VEC`, `FAULT_ADDR`, `CUR_PRIV`, `PREV_PRIV`, `XLAT_VA`
- `0x003F00B8..0x003F00F0`: `CORE_ID`, `CPU1_*`, `CPU0_CYC`, 8 Hardware Spinlocks (`0xD0..0xEC`)
- `0x003F0100..0x003F0114`: Virtual UDP NIC (`NET_STATUS/ADDR/LEN/CMD/PORT/PEER`)
- `0x003F0120..0x003F0130`: Inbound TCP Server (`TCP_STATUS/ADDR/LEN/CMD/PORT`)
- `0x003F0140..0x003F0158`: Audio Ch1..3 + 64-sample Scope (`AUD1..3`, `AUD_WAVE_IDX`)
- `0x003F0160..0x003F017C`: Display Mode/W/H, `RAM_MB`, 2D Blitter DMA (`BLIT_DST/SRC/CNT/CMD`)
- `0x003F0180..0x003F0194`: Outbound TCP Client (`TCPC_STATUS/ADDR/LEN/CMD/PORT/IP` — IPv4 only, no DNS/TLS!)
- `0x003F01A0..0x003F01DC`: Multi-Core SMP (`NUM_CORES`, `SMP_SEL/ENTRY/SP/START`, `CPU2..7_CYC`), HW Debug (`DBG_BP`, `DBG_STEP`), `BLIT_AUX`, `BOOT_DISP`
- `0x003F01E0..0x003F01FC`: `MOUSE_WHEEL`, `CORE_IDLE`, `CPU_CYC_VAL`, 2D GPU Stride (`GPU_W/H/DST_STRIDE/SRC_STRIDE`)
- `0x003F0200..0x003F0208`: **HCR-001 Hardware RTC** (`MMIO_RTC_DATE`, `MMIO_RTC_TIME`, `MMIO_RTC_EPOCH`) — **ACTIVE**
- `0x003F0210..0x003F0244`: **HCR-002 NetBridge** (`MMIO_DNS_*` + Async `MMIO_HTTP_*` WinHTTP TLS) — **ACTIVE**
- `0x003F0250..0x003F028C`: **HCR-004 Symphony DSP + Clipboard** (`MMIO_DSP_*` 8-Ch FM/16-Band Spectrum + `MMIO_HCLIP_*`) — **ACTIVE**
- `0x003F0290..0x003F02B4`: **HCR-005 GFX2 Glass Engine** (`MMIO_GFX2_*` AA Rounded-Rect + Real Frosted-Glass Blur DMA) — **ACTIVE**
- `0x003F02B8..0x003F02DC`: **HCR-006 GLYPH Vector Font Engine** (`MMIO_GLYPH_*` 10..64px AA Segoe UI/Consolas Rasterizer) — **ACTIVE**
- `0x003F02E0..0x003F0304`: **HCR-007 IMGDEC PNG/JPEG Engine** (`MMIO_IMGDEC_*` Hardware PNG/JPEG/GIF/BMP Decoder & Bicubic Scaler) — **ACTIVE**
- `0x003F0308..0x003F0330`: **HCR-008 GPU3D TITAN Engine** (`MMIO_GPU3D_*` Batch Gouraud Triangle Rasterizer + 32-bit Z-Buffer) — **ACTIVE**

## 3. FREE MMIO Address Space for Future HCRs
- **`0x003F0334 .. 0x003FFFFC`** is completely UNASSIGNED!
- **Notable Missing Hardware** (requires VM HCR if needed):
  - 8-Channel FM/DSP Audio + 16-Band Spectrum
  - Hardware DNS Resolver (`getaddrinfo`)
  - Native Async HTTPS/TLS Client + Custom Auth Header
  - Real-Time Wall Clock (Hardware RTC Date/Time)
  - Host Clipboard Paste (`Ctrl+V`) Bridge
  - 128-bit SIMD ISA (`0x35..0x39`)
