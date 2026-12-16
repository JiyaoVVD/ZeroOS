/*
 * ZeroStack ZS-32 Virtual Machine v2.0 (Layer 0 - Virtual Hardware)
 * Pure C + native Win32 API (zero third-party libraries).
 *
 * Implements:
 *   - ZS-32 32-bit RISC-like CPU (16 registers, 43 instructions incl. ECALL)
 *   - 4 MB flat RAM + 320x200 32-bit RGB framebuffer + BMP screenshot dumper
 *   - Keyboard bitmask + ASCII/Navigation char FIFO + Mouse MMIO
 *   - Serial I/O MMIO + In-RAM Pipe DMA (for in-OS self-hosted compilation)
 *   - Virtual 2 MB (4096 x 512B sector) persistent block disk DMA
 *   - Hardware ECALL trap vector (MMIO_TRAP_VEC) for ZeroOS syscalls
 *   - Win32 waveOut chiptune audio synthesizer (square / saw / noise)
 */

#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <winhttp.h>
#include <mmsystem.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <time.h>

#define RAM_SIZE          (512u * 1024u * 1024u)
#define USER_VA_LIMIT     (4u * 1024u * 1024u)
#define VRAM_BASE         0x00380000u
#define VRAM_W            320
#define VRAM_H            200
#define VRAM_BYTES        (VRAM_W * VRAM_H * 4)
#define VRAM_HI_BASE      0x00C00000u
#define VRAM_HI_W         640
#define VRAM_HI_H         400
#define VRAM_HD_BASE      0x01000000u
#define VRAM_HD_W         1280
#define VRAM_HD_H         720
#define MMIO_BASE         0x003F0000u
#define MMIO_END          0x00400000u
#define INITIAL_SP        0x0037FFF0u

/* Hardware MMU Page Table Entry (PTE) flags (4 KB pages) */
#define PTE_V             1u  /* Present / Valid */
#define PTE_W             2u  /* Writable */
#define PTE_U             4u  /* User-Mode accessible */
#define PRIV_KERN         0u
#define PRIV_USER         1u

/* MMIO Registers */
#define MMIO_KEY_STATE    0x003F0000u
#define MMIO_KEY_EVENT    0x003F0004u
#define MMIO_TIMER_MS     0x003F0008u
#define MMIO_FRAMES       0x003F000Cu
#define MMIO_VSYNC        0x003F0010u
#define MMIO_RAND         0x003F0014u
#define MMIO_MOUSE_X      0x003F0018u
#define MMIO_MOUSE_Y      0x003F001Cu
#define MMIO_SER_IN       0x003F0020u
#define MMIO_SER_OUT      0x003F0024u
#define MMIO_DBG_OUT      0x003F0028u
#define MMIO_DISK_SEC     0x003F0030u
#define MMIO_DISK_ADDR    0x003F0034u
#define MMIO_DISK_CMD     0x003F0038u
#define MMIO_AUD_FREQ     0x003F0040u
#define MMIO_AUD_CTRL     0x003F0044u
#define MMIO_EXIT         0x003F0050u
#define MMIO_TRAP_VEC     0x003F0054u
#define MMIO_EPC          0x003F0058u
#define MMIO_IRQ_VEC      0x003F005Cu
#define MMIO_MOUSE_BTN    0x003F0060u
#define MMIO_CHAR_IN      0x003F0064u
#define MMIO_IRQ_EN       0x003F0068u
#define MMIO_IRQ_PERIOD   0x003F006Cu
/* RAM-Pipe MMIO (redirects SER_IN / SER_OUT to RAM buffers for in-OS toolchain) */
#define MMIO_PIPE_MODE    0x003F0070u /* bit0: redirect SER_IN, bit1: redirect SER_OUT */
#define MMIO_PIPE_IN_ADDR 0x003F0074u
#define MMIO_PIPE_IN_LEN  0x003F0078u
#define MMIO_PIPE_IN_POS  0x003F007Cu
#define MMIO_PIPE_OUT_ADR 0x003F0080u
#define MMIO_PIPE_OUT_CAP 0x003F0084u
#define MMIO_PIPE_OUT_LEN 0x003F0088u
#define MMIO_IRQ_CAUSE    0x003F008Cu
#define MMIO_CYCLES_LO    0x003F0090u
#define MMIO_PREV_IRQ_EN  0x003F0094u
/* Hardware MMU & Privilege Registers (v4.0) */
#define MMIO_PTBR         0x003F0098u /* Physical address of 4KB Page Table (1024 PTEs) */
#define MMIO_MMU_EN       0x003F009Cu /* 0=MMU off, 1=MMU active in User Mode */
#define MMIO_NEXT_PRIV    0x003F00A0u /* Privilege loaded on next ERET (0=Kern, 1=User) */
#define MMIO_FAULT_VEC    0x003F00A4u /* Page Fault / Protection Fault handler PC */
#define MMIO_FAULT_ADDR   0x003F00A8u /* Faulting virtual address */
#define MMIO_CUR_PRIV     0x003F00ACu /* Current privilege (0=Kern, 1=User) */
#define MMIO_PREV_PRIV    0x003F00B0u /* Saved privilege prior to last trap/IRQ/fault */
#define MMIO_XLAT_VA      0x003F00B4u /* W: VA to translate via PTBR, R: PA (or 0xFFFFFFFF) */
/* Dual-Core SMP & Hardware Atomic Spinlock Registers (v5.0) */
#define MMIO_CORE_ID      0x003F00B8u /* R: 0 on Core 0 (BSP), 1 on Core 1 (AP) */
#define MMIO_CPU1_ENTRY   0x003F00BCu /* R/W: Core 1 initial PC */
#define MMIO_CPU1_SP      0x003F00C0u /* R/W: Core 1 initial SP */
#define MMIO_CPU1_START   0x003F00C4u /* W: 1=cold boot Core 1, 0=pause, 2=resume; R: active */
#define MMIO_CPU1_CYC     0x003F00C8u /* R: Core 1 cycle counter low 32 bits */
#define MMIO_CPU0_CYC     0x003F00CCu /* R: Core 0 cycle counter low 32 bits */
#define MMIO_LOCK_BASE    0x003F00D0u /* 8 Hardware Test-And-Set Spinlocks (0xD0..0xEC) */
#define MMIO_LOCK_END     0x003F00F0u
#define MAX_CORES         16
#define MAX_HW_LOCKS      8
/* Virtual Network Interface Card (NIC) MMIO (v6.0 - Winsock2 UDP / Loopback) */
#define MMIO_NET_STATUS   0x003F0100u /* R: bit0=link_up, bit1=rx_ready, [15:8]=rx_cnt */
#define MMIO_NET_ADDR     0x003F0104u /* R/W: DMA RAM physical address (max 512B pkt) */
#define MMIO_NET_LEN      0x003F0108u /* R/W: TX len (W) / last RX len (R) */
#define MMIO_NET_CMD      0x003F010Cu /* W: 1=TX send, 2=RX dequeue */
#define MMIO_NET_PORT     0x003F0110u /* R: Local UDP port (0=loopback) */
#define MMIO_NET_PEER     0x003F0114u /* R/W: Remote peer UDP port */
#define NET_MAX_PKT       512
#define NET_RX_SLOTS      16

/* Virtual TCP Listener NIC (v7.0 - Winsock2 Non-Blocking TCP for ZeroHTTP) */
#define MMIO_TCP_STATUS   0x003F0120u
#define MMIO_TCP_ADDR     0x003F0124u
#define MMIO_TCP_LEN      0x003F0128u
#define MMIO_TCP_CMD      0x003F012Cu
#define MMIO_TCP_PORT     0x003F0130u
#define TCP_MAX_BUF       4096u

/* 4-Channel Polyphonic Audio + Hardware Oscilloscope MMIO (v8.0 - ZeroSynth) */
#define MMIO_AUD1_FREQ    0x003F0140u
#define MMIO_AUD1_CTRL    0x003F0144u
#define MMIO_AUD2_FREQ    0x003F0148u
#define MMIO_AUD2_CTRL    0x003F014Cu
#define MMIO_AUD3_FREQ    0x003F0150u
#define MMIO_AUD3_CTRL    0x003F0154u
#define MMIO_AUD_WAVE_IDX 0x003F0158u /* W: scope idx 0..63, R: mixed PCM byte */
#define AUD_CHANS         4
#define AUD_SCOPE_LEN     64

/* Hardware Display Mode Controller & 2D Blitter DMA (v10.0 - 640x400 Hi-Res) */
#define MMIO_DISP_MODE    0x003F0160u /* R/W: 0=320x200@0x380000, 1=640x400@0xC00000 */
#define MMIO_DISP_W       0x003F0164u /* R: active display width (320 or 640) */
#define MMIO_DISP_H       0x003F0168u /* R: active display height (200 or 400) */
#define MMIO_RAM_MB       0x003F016Cu /* R: installed physical RAM in MB (16) */
#define MMIO_BLIT_DST     0x003F0170u /* R/W: 2D Blitter DMA destination PA */
#define MMIO_BLIT_SRC     0x003F0174u /* R/W: 2D Blitter DMA source PA or 32-bit fill color */
#define MMIO_BLIT_CNT     0x003F0178u /* R/W: 2D Blitter DMA 32-bit word count */
#define MMIO_BLIT_CMD     0x003F017Cu /* W: 1=FILL32, 2=COPY32 */

/* Virtual TCP Client NIC (v10.0 - Winsock2 Outbound TCP for ZeroBrowser / zget) */
#define MMIO_TCPC_STATUS  0x003F0180u /* R: bit0=connected, bit2=rx_ready, bit3=err */
#define MMIO_TCPC_ADDR    0x003F0184u /* R/W: DMA RAM physical address */
#define MMIO_TCPC_LEN     0x003F0188u /* R/W: TX/RX byte count (max 4096 B; -1 EOF) */
#define MMIO_TCPC_CMD     0x003F018Cu /* W: 1=CONNECT, 2=SEND, 3=RECV, 4=CLOSE */
#define MMIO_TCPC_PORT    0x003F0190u /* R/W: Remote TCP port (default 8080) */
#define MMIO_TCPC_IP      0x003F0194u /* R/W: Remote IPv4 big-endian (0x7F000001) */

/* Quad-Core Symmetric SMP Controller (v11.0 - Cores 0..3) */
#define MMIO_NUM_CORES    0x003F01A0u /* R: installed CPU core count (4) */
#define MMIO_SMP_SEL      0x003F01A4u /* R/W: selected AP core index (1..3) */
#define MMIO_SMP_ENTRY    0x003F01A8u /* R/W: entry PC for selected AP core */
#define MMIO_SMP_SP       0x003F01ACu /* R/W: initial SP for selected AP core */
#define MMIO_SMP_START    0x003F01B0u /* W: 1=cold boot, 0=pause, 2=resume; R: active mask */
#define MMIO_CPU2_CYC     0x003F01B4u /* R: Core 2 cycle counter low 32 bits */
#define MMIO_CPU3_CYC     0x003F01B8u /* R: Core 3 cycle counter low 32 bits */

/* Hardware Debugger Unit (v12.0 - Per-Core Breakpoint & Single-Step Trap) */
#define MMIO_DBG_BP       0x003F01C0u /* R/W: User VA instruction breakpoint (0=off) */
#define MMIO_DBG_STEP     0x003F01C4u /* R/W: bit0=single-step trap(cause=5), bit1=skip-bp-once */

/* ZS-32 v13.0 HD Display, Blitter Aux & Octa-Core SMP Telemetry (v13.0) */
#define MMIO_BLIT_AUX     0x003F01C8u /* R/W: Blitter aux color (GRAD_H32 end RGB) */
#define MMIO_BOOT_DISP    0x003F01CCu /* R: Preferred boot display mode (2=1280x720 HD, 1=640x400) */
#define MMIO_CPU4_CYC     0x003F01D0u /* R: Core 4 cycle counter low 32 bits */
#define MMIO_CPU5_CYC     0x003F01D4u /* R: Core 5 cycle counter low 32 bits */
#define MMIO_CPU6_CYC     0x003F01D8u /* R: Core 6 cycle counter low 32 bits */
#define MMIO_CPU7_CYC     0x003F01DCu /* R: Core 7 cycle counter low 32 bits */
#define MMIO_MOUSE_WHEEL  0x003F01E0u /* R: Signed mouse wheel delta (read clears to 0) */
/* ZS-32 v14.0 "HYPERION" 16-Core Idle Yield, Telemetry & Hardware 2D GPU (v14.0) */
#define MMIO_CORE_IDLE      0x003F01E4u /* W: Signal AP core idle (yields host thread / fast-forwards IRQ) */
#define MMIO_CPU_CYC_VAL    0x003F01E8u /* R: Cycle counter low 32 bits of core selected by MMIO_SMP_SEL */
#define MMIO_GPU_W          0x003F01F0u /* R/W: 2D GPU rectangle width in pixels */
#define MMIO_GPU_H          0x003F01F4u /* R/W: 2D GPU rectangle height in pixels */
#define MMIO_GPU_DST_STRIDE 0x003F01F8u /* R/W: 2D GPU destination stride in pixels */
#define MMIO_GPU_SRC_STRIDE 0x003F01FCu /* R/W: 2D GPU source stride in pixels */
#define MMIO_RTC_DATE       0x003F0200u /* R: HCR-001 [31:16]=year, [15:8]=mon, [7:0]=day */
#define MMIO_RTC_TIME       0x003F0204u /* R: HCR-001 [27:24]=wday, [23:16]=hr, [15:8]=min, [7:0]=sec */
#define MMIO_RTC_EPOCH      0x003F0208u /* R: HCR-001 32-bit UNIX timestamp seconds */
#define MMIO_DNS_HOST_ADDR  0x003F0210u /* R/W: HCR-002 DNS hostname guest PA */
#define MMIO_DNS_CMD        0x003F0214u /* W:   HCR-002 1=Start DNS lookup, 0=Reset */
#define MMIO_DNS_STATUS     0x003F0218u /* R:   HCR-002 0=Idle,1=Busy,2=Done,3=Err */
#define MMIO_DNS_RESULT_IP  0x003F021Cu /* R:   HCR-002 IPv4 big-endian */
#define MMIO_HTTP_URL_ADDR  0x003F0220u /* R/W: HCR-002 URL guest PA */
#define MMIO_HTTP_BODY_ADDR 0x003F0224u /* R/W: HCR-002 POST body guest PA */
#define MMIO_HTTP_BODY_LEN  0x003F0228u /* R/W: HCR-002 POST body byte length */
#define MMIO_HTTP_HDR_ADDR  0x003F022Cu /* R/W: HCR-002 Extra headers guest PA */
#define MMIO_HTTP_RESP_ADDR 0x003F0230u /* R/W: HCR-002 Response dest guest PA */
#define MMIO_HTTP_RESP_CAP  0x003F0234u /* R/W: HCR-002 Response buffer capacity */
#define MMIO_HTTP_CMD       0x003F0238u /* W:   HCR-002 1=GET, 2=POST, 0=Reset */
#define MMIO_HTTP_STATUS    0x003F023Cu /* R:   HCR-002 0=Idle,1=Busy,2=Done,3=Err */
#define MMIO_HTTP_CODE      0x003F0240u /* R:   HCR-002 HTTP status code */
#define MMIO_HTTP_RESP_LEN  0x003F0244u /* R:   HCR-002 Response bytes written */
#define MMIO_DSP_CH_SEL     0x003F0250u /* R/W: HCR-004 8-Ch FM/DSP channel selector 0..7 */
#define MMIO_DSP_FREQ       0x003F0254u /* R/W: HCR-004 selected ch frequency (Hz) */
#define MMIO_DSP_CTRL       0x003F0258u /* R/W: HCR-004 [0]=gate,[3:1]=wave,[15:8]=vol */
#define MMIO_DSP_FM_MOD     0x003F025Cu /* R/W: HCR-004 [7:0]=ratio*16,[15:8]=depth */
#define MMIO_DSP_FX         0x003F0260u /* R/W: HCR-004 [7:0]=lpf,[15:8]=reverb */
#define MMIO_DSP_SPEC_IDX   0x003F0264u /* R/W: HCR-004 spectrum band index 0..15 */
#define MMIO_DSP_SPEC_VAL   0x003F0268u /* R:   HCR-004 spectrum band energy 0..255 */
#define MMIO_DSP_CAPS       0x003F026Cu /* R:   HCR-004 capability sig 0x53594D08 */
#define MMIO_HCLIP_ADDR     0x003F0280u /* R/W: HCR-004 host clipboard guest PA */
#define MMIO_HCLIP_CAP      0x003F0284u /* R/W: HCR-004 clipboard cap / write len */
#define MMIO_HCLIP_CMD      0x003F0288u /* W:   HCR-004 1=Host->Guest, 2=Guest->Host */
#define MMIO_HCLIP_LEN      0x003F028Cu /* R:   HCR-004 actual bytes transferred */
#define MMIO_GFX2_FB_ADDR   0x003F0290u /* R/W: HCR-005 target 32-bit FB guest PA */
#define MMIO_GFX2_STRIDE    0x003F0294u /* R/W: HCR-005 framebuffer row stride */
#define MMIO_GFX2_X         0x003F0298u /* R/W: HCR-005 rect X */
#define MMIO_GFX2_Y         0x003F029Cu /* R/W: HCR-005 rect Y */
#define MMIO_GFX2_W         0x003F02A0u /* R/W: HCR-005 rect W */
#define MMIO_GFX2_H         0x003F02A4u /* R/W: HCR-005 rect H */
#define MMIO_GFX2_RADIUS    0x003F02A8u /* R/W: HCR-005 corner/blur radius */
#define MMIO_GFX2_COLOR     0x003F02ACu /* R/W: HCR-005 0xAARRGGBB color/tint */
#define MMIO_GFX2_CMD       0x003F02B0u /* W:   HCR-005 1=AAFill, 2=FrostedBlur, 3=AABorder */
#define MMIO_GFX2_CAPS      0x003F02B4u /* R:   HCR-005 capability sig 0x47465832 ("GFX2") */
#define MMIO_GLYPH_FB_ADDR  0x003F02B8u /* R/W: HCR-006 target 32-bit FB guest PA */
#define MMIO_GLYPH_STRIDE   0x003F02BCu /* R/W: HCR-006 framebuffer row stride */
#define MMIO_GLYPH_X        0x003F02C0u /* R/W: HCR-006 text X */
#define MMIO_GLYPH_Y        0x003F02C4u /* R/W: HCR-006 text Y */
#define MMIO_GLYPH_SIZE     0x003F02C8u /* R/W: HCR-006 [7:0]=px(10..64), b16=bold, b17=mono */
#define MMIO_GLYPH_COLOR    0x003F02CCu /* R/W: HCR-006 0xAARRGGBB (AA=0 => 255) */
#define MMIO_GLYPH_STR_ADDR 0x003F02D0u /* R/W: HCR-006 NUL-terminated string guest PA */
#define MMIO_GLYPH_CMD      0x003F02D4u /* W:   HCR-006 1=Draw AA text, 2=Measure width */
#define MMIO_GLYPH_OUT_W    0x003F02D8u /* R:   HCR-006 pixel width of last text */
#define MMIO_GLYPH_CAPS     0x003F02DCu /* R:   HCR-006 capability sig 0x474C5950 ("GLYP") */
#define MMIO_IMGDEC_SRC_ADDR 0x003F02E0u /* R/W: HCR-007 compressed PNG/JPEG guest PA */
#define MMIO_IMGDEC_SRC_LEN  0x003F02E4u /* R/W: HCR-007 compressed byte length */
#define MMIO_IMGDEC_DST_ADDR 0x003F02E8u /* R/W: HCR-007 decoded 0x00RRGGBB dest PA */
#define MMIO_IMGDEC_MAX_W    0x003F02ECu /* R/W: HCR-007 target width (0=orig) */
#define MMIO_IMGDEC_MAX_H    0x003F02F0u /* R/W: HCR-007 target height (0=orig) */
#define MMIO_IMGDEC_CMD      0x003F02F4u /* W:   HCR-007 1=Decode+Scale, 2=Probe */
#define MMIO_IMGDEC_OUT_W    0x003F02F8u /* R:   HCR-007 output/original width */
#define MMIO_IMGDEC_OUT_H    0x003F02FCu /* R:   HCR-007 output/original height */
#define MMIO_IMGDEC_STATUS   0x003F0300u /* R:   HCR-007 0=Idle, 1=OK, 2=Error */
#define MMIO_IMGDEC_CAPS     0x003F0304u /* R:   HCR-007 capability sig 0x494D4731 ("IMG1") */
#define MMIO_GPU3D_FB        0x003F0308u /* R/W: HCR-008 target 32-bit FB guest PA */
#define MMIO_GPU3D_ZBUF      0x003F030Cu /* R/W: HCR-008 32-bit Z-Buffer guest PA */
#define MMIO_GPU3D_W         0x003F0310u /* R/W: HCR-008 viewport width */
#define MMIO_GPU3D_H         0x003F0314u /* R/W: HCR-008 viewport height */
#define MMIO_GPU3D_STRIDE    0x003F0318u /* R/W: HCR-008 FB row stride (pixels) */
#define MMIO_GPU3D_CLEAR_COL 0x003F031Cu /* R/W: HCR-008 clear color 0x00RRGGBB */
#define MMIO_GPU3D_VBUF      0x003F0320u /* R/W: HCR-008 triangle batch guest PA (36B/tri) */
#define MMIO_GPU3D_TRI_CNT   0x003F0324u /* R/W: HCR-008 triangle count in batch */
#define MMIO_GPU3D_CMD       0x003F0328u /* W:   HCR-008 1=Clear, 2=Gouraud+ZBuf, 3=Wire */
#define MMIO_GPU3D_PIX_OUT   0x003F032Cu /* R:   HCR-008 pixels written in last Cmd 2/3 */
#define MMIO_GPU3D_CAPS      0x003F0330u /* R:   HCR-008 capability sig 0x54495433 ("TIT3") */

/* Key bitmasks */
#define KEY_UP     (1u << 0)
#define KEY_DOWN   (1u << 1)
#define KEY_LEFT   (1u << 2)
#define KEY_RIGHT  (1u << 3)
#define KEY_SPACE  (1u << 4)
#define KEY_ENTER  (1u << 5)
#define KEY_ESC    (1u << 6)
#define KEY_Z      (1u << 7)
#define KEY_X      (1u << 8)
#define KEY_P      (1u << 9)

/* Special char codes for MMIO_CHAR_IN */
#define CH_UP      0x80u
#define CH_DOWN    0x81u
#define CH_LEFT    0x82u
#define CH_RIGHT   0x83u
#define CH_F5      0x85u
#define CH_ALTTAB  0x86u

/* Opcodes */
enum {
    OP_HALT  = 0x00,
    OP_ADD   = 0x01, OP_SUB  = 0x02, OP_MUL  = 0x03, OP_DIV  = 0x04,
    OP_MOD   = 0x05, OP_AND  = 0x06, OP_OR   = 0x07, OP_XOR  = 0x08,
    OP_SHL   = 0x09, OP_SHR  = 0x0A, OP_SAR  = 0x0B, OP_SLT  = 0x0C,
    OP_SLTU  = 0x0D, OP_SEQ  = 0x0E, OP_SNE  = 0x0F,
    OP_ADDI  = 0x10, OP_ANDI = 0x11, OP_ORI  = 0x12, OP_XORI = 0x13,
    OP_SHLI  = 0x14, OP_SHRI = 0x15, OP_SARI = 0x16, OP_SLTI = 0x17,
    OP_LUI   = 0x18,
    OP_LDW   = 0x19, OP_LDH  = 0x1A, OP_LDHU = 0x1B, OP_LDB  = 0x1C, OP_LDBU = 0x1D,
    OP_STW   = 0x1E, OP_STH  = 0x1F, OP_STB  = 0x20,
    OP_BEQ   = 0x21, OP_BNE  = 0x22, OP_BLT  = 0x23, OP_BGE  = 0x24,
    OP_BLTU  = 0x25, OP_BGEU = 0x26,
    OP_JAL   = 0x27, OP_JALR = 0x28,
    OP_UDIV  = 0x29, OP_UMOD = 0x2A,
    OP_ECALL = 0x2B, OP_ERET = 0x2C,
    /* ZS-32 v9.0 IEEE-754 Single-Precision Hardware FPU (Zfinx-style GPR) */
    OP_FADD  = 0x2D, OP_FSUB = 0x2E, OP_FMUL = 0x2F, OP_FDIV = 0x30,
    OP_FSQRT = 0x31, OP_ITOF = 0x32, OP_FTOI = 0x33, OP_FLT  = 0x34,
    /* HCR-003: 128-bit 4-wide IEEE-754 SIMD Vector Instructions */
    OP_VADD4 = 0x35, OP_VSUB4 = 0x36, OP_VMUL4 = 0x37, OP_VDOT4 = 0x38, OP_VSCALE4 = 0x39
};

#define DISK_SECTORS 262144u
#define SECTOR_SIZE  512u
#define DISK_SIZE    (DISK_SECTORS * SECTOR_SIZE)

#include "zs32_jit.h"

/* Scripted inputs for headless verification */
typedef struct {
    uint32_t start_frame;
    uint32_t end_frame;
    uint32_t mask;
} KeyScript;

typedef struct {
    uint32_t start_frame;
    uint32_t end_frame;
    int32_t  x;
    int32_t  y;
    uint32_t btn;
} MouseScript;

typedef struct {
    uint32_t frame;
    char     text[128];
    int      sent;
} TypeScript;

/* Audio synthesizer state (Win32 waveOut) */
#define AUD_RATE    22050
#define AUD_SAMPLES 368
#define AUD_BUFS    4

typedef struct {
    HWAVEOUT hwo;
    WAVEHDR  hdr[AUD_BUFS];
    uint8_t  buf[AUD_BUFS][AUD_SAMPLES];
    int      cur_buf;
    int      active;
    uint32_t phase[AUD_CHANS];
    uint32_t lfsr[AUD_CHANS];
    uint32_t freq[AUD_CHANS];
    uint32_t ctrl[AUD_CHANS];
    uint8_t  scope[AUD_SCOPE_LEN];
    uint32_t scope_idx;
} AudioState;

/* Per-Core CPU + MMU + Direct Software TLB + Lock-Free JIT State (ZS-32 v14.0) */
typedef struct {
    uint32_t id;
    volatile int active;
    uint32_t r[16];
    uint32_t pc;
    uint32_t trap_vec;
    uint32_t epc;
    uint32_t irq_vec;
    uint32_t irq_enable;
    uint32_t prev_irq_en;
    uint32_t irq_period;
    uint32_t irq_counter;
    uint32_t irq_cause;
    uint32_t ptbr;
    uint32_t mmu_en;
    uint32_t priv_mode;
    uint32_t prev_priv;
    uint32_t next_priv;
    uint32_t fault_vec;
    uint32_t fault_addr;
    uint32_t xlat_res;
    uint32_t dbg_bp;
    uint32_t dbg_step;
    int      trapped_inst;
    volatile int idle_hint;
    uint64_t cycles;
    /* Per-Core Hardware 2D GPU / Blitter DMA Channel (16 lock-free channels!) */
    uint32_t blit_dst;
    uint32_t blit_src;
    uint32_t blit_cnt;
    uint32_t blit_aux;
    uint32_t gpu_w;
    uint32_t gpu_h;
    uint32_t gpu_dst_stride;
    uint32_t gpu_src_stride;
    /* Direct Software TLB (1024 x 4KB pages -> host pointer, NULL = miss/fault) */
    uint8_t *tlb_r[1024];
    uint8_t *tlb_w[1024];
    uint32_t tlb_gen;
#if ZS32_HAS_JIT
    CoreJit  jit;
#endif
} Core;

struct VM;
typedef struct {
    struct VM *vm;
    int        core_id;
} ApThreadArg;

/* Virtual Machine State (512MB RAM, 128MB Disk, 16-Core MT SMP, Hardware 2D GPU) */
typedef struct VM {
    uint8_t  *ram;
    Core     cores[MAX_CORES];
    uint32_t cpu1_entry;
    uint32_t cpu1_sp;
    uint32_t smp_sel;
    uint32_t ap_entry[MAX_CORES];
    uint32_t ap_sp[MAX_CORES];
    volatile uint32_t hw_locks[MAX_HW_LOCKS];
    int      lock_owner[MAX_HW_LOCKS];
    volatile int halted;
    int      exit_code;
    uint64_t total_cycles;
    uint64_t max_cycles;
    int      trace;
    int      fpga_mode;
    FILE    *trace_fp;
    uint64_t trace_count;
    uint64_t trace_max;
    int      use_mt;
    int      no_jit;
    volatile uint32_t tlb_global_gen;
    volatile uint32_t jit_global_gen;
    uint8_t     jit_exec_page[RAM_SIZE >> 12];
    HANDLE      ap_threads[MAX_CORES];
    ApThreadArg ap_args[MAX_CORES];

    /* Display & Timing */
    int      headless;
    int      scale;
    uint32_t frame_count;
    uint32_t max_frames;
    uint32_t sim_timer_ms;
    uint64_t c0_last_vsync_cyc;
    LARGE_INTEGER qpc_freq;
    LARGE_INTEGER qpc_start;
    LARGE_INTEGER qpc_last_frame;
    HWND     hwnd;
    HDC      hdc;
    int      win_closed;
    const char *dump_fb_path;

    /* Keyboard & ASCII Char FIFO */
    uint32_t key_state;
    uint32_t key_fifo[64];
    int      key_head, key_tail;
    uint32_t char_fifo[256];
    int      char_head, char_tail;
    KeyScript key_scripts[64];
    int      key_script_count;
    TypeScript type_scripts[32];
    int      type_script_count;

    /* Mouse */
    int32_t  mouse_x;
    int32_t  mouse_y;
    uint32_t mouse_btn;
    int32_t  mouse_wheel;
    MouseScript mouse_scripts[64];
    int      mouse_script_count;

    /* Hardware PRNG */
    uint32_t prng;

    /* Serial I/O & RAM-Pipe */
    const char *in_paths[32];
    int      in_path_count;
    int      in_path_idx;
    FILE    *ser_in;
    FILE    *ser_out;
    int      ser_in_owns;
    int      ser_out_owns;
    uint32_t pipe_mode;
    uint32_t pipe_in_addr;
    uint32_t pipe_in_len;
    uint32_t pipe_in_pos;
    uint32_t pipe_out_addr;
    uint32_t pipe_out_cap;
    uint32_t pipe_out_len;

    /* Virtual Disk (128 MB VirtualAlloc) */
    uint8_t  *disk;
    const char *disk_path;
    uint32_t disk_sec;
    uint32_t disk_addr;
    int      disk_dirty;

    /* Audio */
    AudioState audio;
    int        no_audio;

    /* Virtual NIC (v6.0 - Winsock2 UDP / Internal Loopback) */
    SOCKET   net_sock;
    int      net_wsa_ok;
    uint32_t net_port;
    uint32_t net_peer;
    uint32_t net_addr;
    uint32_t net_len;
    uint8_t  net_rx_q[NET_RX_SLOTS][NET_MAX_PKT];
    uint32_t net_rx_len[NET_RX_SLOTS];
    int      net_rx_head;
    int      net_rx_tail;
    uint32_t pace_ms;

    /* Virtual TCP Listener (v7.0 - Winsock2 Non-Blocking TCP Server) */
    SOCKET   tcp_listen_sock;
    SOCKET   tcp_client_sock;
    uint32_t tcp_port;
    uint32_t tcp_addr;
    uint32_t tcp_len;

    /* Hardware Display Mode Controller & 2D Blitter DMA (v10.0 / v13.0 HD) */
    uint32_t disp_mode;
    uint32_t disp_w;
    uint32_t disp_h;
    uint32_t disp_vram;
    uint32_t boot_disp_pref; /* 0=auto (HD in GUI, 640 in headless), 1=640x400, 2=1280x720 */
    uint32_t blit_dst;
    uint32_t blit_src;
    uint32_t blit_cnt;
    uint32_t blit_aux;
    uint32_t gpu_w;
    uint32_t gpu_h;
    uint32_t gpu_dst_stride;
    uint32_t gpu_src_stride;
    /* Virtual TCP Client NIC (ZeroOS 17.0 ZeroBrowser / zget) */
    SOCKET   tcpc_sock;
    uint32_t tcpc_addr;
    uint32_t tcpc_len;
    uint32_t tcpc_port;
    uint32_t tcpc_ip;
    uint32_t tcpc_err;
} VM;

static VM g_vm;

static inline int32_t sext14(uint32_t x) {
    return (int32_t)(x << 18) >> 18;
}

static inline int32_t sext22(uint32_t x) {
    return (int32_t)(x << 10) >> 10;
}

static inline uint32_t read_u32_le(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static inline float u2f(uint32_t u) {
    float f;
    memcpy(&f, &u, sizeof(f));
    return f;
}

static inline uint32_t f2u(float f) {
    uint32_t u;
    memcpy(&u, &f, sizeof(u));
    return u;
}

static inline void write_u32_le(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v & 0xFF);
    p[1] = (uint8_t)((v >> 8) & 0xFF);
    p[2] = (uint8_t)((v >> 16) & 0xFF);
    p[3] = (uint8_t)((v >> 24) & 0xFF);
}

/* --- BMP Framebuffer Writer (Zero external libs, supports 320x200 & 640x400!) --- */
static int save_bmp(const char *path, const uint8_t *vram, int w, int h) {
    FILE *f = fopen(path, "wb");
    if (!f) {
        fprintf(stderr, "[zsvm] Failed to open BMP output: %s\n", path);
        return -1;
    }
    uint32_t row_bytes = (uint32_t)w * 3u;
    uint32_t img_size = row_bytes * (uint32_t)h;
    uint32_t file_size = 54u + img_size;
    uint8_t hdr[54];
    memset(hdr, 0, sizeof(hdr));
    hdr[0] = 'B'; hdr[1] = 'M';
    write_u32_le(hdr + 2, file_size);
    write_u32_le(hdr + 10, 54);
    write_u32_le(hdr + 14, 40);
    write_u32_le(hdr + 18, (uint32_t)w);
    write_u32_le(hdr + 22, (uint32_t)h);
    hdr[26] = 1;
    hdr[28] = 24;
    write_u32_le(hdr + 34, img_size);
    fwrite(hdr, 1, 54, f);

    uint8_t row[VRAM_HD_W * 3];
    for (int y = h - 1; y >= 0; y--) {
        const uint8_t *src = vram + (size_t)y * (size_t)w * 4u;
        for (int x = 0; x < w; x++) {
            uint32_t px = read_u32_le(src + x * 4);
            row[x * 3 + 0] = (uint8_t)(px & 0xFF);
            row[x * 3 + 1] = (uint8_t)((px >> 8) & 0xFF);
            row[x * 3 + 2] = (uint8_t)((px >> 16) & 0xFF);
        }
        fwrite(row, 1, row_bytes, f);
    }
    fclose(f);
    return 0;
}

/* --- Win32 4-Channel Polyphonic Audio Synthesizer + Oscilloscope (v8.0) --- */
static void audio_reset_state(AudioState *a) {
    static const uint32_t seeds[AUD_CHANS] = { 0xACE1u, 0xBEEFu, 0xCAFEu, 0x1337u };
    for (int c = 0; c < AUD_CHANS; c++) {
        a->phase[c] = 0;
        a->lfsr[c] = seeds[c];
        a->freq[c] = 0;
        a->ctrl[c] = 0;
    }
    memset(a->scope, 128, AUD_SCOPE_LEN);
    a->scope_idx = 0;
}

static void audio_init(AudioState *a) {
    WAVEFORMATEX wf;
    memset(&wf, 0, sizeof(wf));
    wf.wFormatTag = WAVE_FORMAT_PCM;
    wf.nChannels = 1;
    wf.nSamplesPerSec = AUD_RATE;
    wf.wBitsPerSample = 8;
    wf.nBlockAlign = 1;
    wf.nAvgBytesPerSec = AUD_RATE;
    if (waveOutOpen(&a->hwo, WAVE_MAPPER, &wf, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
        a->active = 0;
        return;
    }
    for (int i = 0; i < AUD_BUFS; i++) {
        memset(a->buf[i], 128, AUD_SAMPLES);
        a->hdr[i].lpData = (LPSTR)a->buf[i];
        a->hdr[i].dwBufferLength = AUD_SAMPLES;
        waveOutPrepareHeader(a->hwo, &a->hdr[i], sizeof(WAVEHDR));
        a->hdr[i].dwFlags |= WHDR_DONE;
    }
    a->cur_buf = 0;
    a->active = 1;
}

static void audio_mix_frame(AudioState *a, uint8_t *dst) {
    uint32_t steps[AUD_CHANS];
    int amps[AUD_CHANS];
    uint32_t waves[AUD_CHANS];
    int any_on = 0;

    for (int c = 0; c < AUD_CHANS; c++) {
        uint32_t f = a->freq[c];
        uint32_t vol = a->ctrl[c] & 0xFFu;
        waves[c] = (a->ctrl[c] >> 8) & 3u;
        if (f > 0 && vol > 0) {
            steps[c] = (uint32_t)(((uint64_t)f << 32) / AUD_RATE);
            amps[c] = (int)(vol >> 2);
            any_on = 1;
        } else {
            steps[c] = 0;
            amps[c] = 0;
        }
    }

    if (!any_on) {
        memset(dst, 128, AUD_SAMPLES);
        memset(a->scope, 128, AUD_SCOPE_LEN);
        return;
    }

    for (int i = 0; i < AUD_SAMPLES; i++) {
        int mix = 0;
        for (int c = 0; c < AUD_CHANS; c++) {
            if (amps[c] == 0) continue;
            uint32_t prev = a->phase[c];
            a->phase[c] += steps[c];
            int amp = amps[c];
            uint32_t w = waves[c];
            int s = 0;
            if (w == 0u) {
                /* Square */
                s = (a->phase[c] & 0x80000000u) ? amp : -amp;
            } else if (w == 1u) {
                /* Sawtooth */
                s = ((int)(a->phase[c] >> 24) - 128) * amp / 128;
            } else if (w == 2u) {
                /* LFSR Noise */
                if (a->phase[c] < prev) {
                    uint32_t l = a->lfsr[c];
                    uint32_t bit = ((l >> 0) ^ (l >> 2) ^ (l >> 3) ^ (l >> 5)) & 1u;
                    a->lfsr[c] = (l >> 1) | (bit << 15);
                }
                s = (a->lfsr[c] & 1u) ? amp : -amp;
            } else {
                /* Triangle */
                int p8 = (int)(a->phase[c] >> 24);
                int tri = (p8 < 128) ? (p8 * 2 - 128) : ((255 - p8) * 2 - 128);
                s = (tri * amp) / 128;
            }
            mix += s;
        }
        int v = 128 + (mix * 3) / 4;
        if (v < 0) v = 0;
        if (v > 255) v = 255;
        dst[i] = (uint8_t)v;
    }

    for (int k = 0; k < AUD_SCOPE_LEN; k++) {
        a->scope[k] = dst[(k * AUD_SAMPLES) / AUD_SCOPE_LEN];
    }
}

static void audio_push_frame(AudioState *a) {
    if (a->active) {
        WAVEHDR *h = &a->hdr[a->cur_buf];
        if (h->dwFlags & WHDR_DONE) {
            audio_mix_frame(a, a->buf[a->cur_buf]);
            waveOutWrite(a->hwo, h, sizeof(WAVEHDR));
            a->cur_buf = (a->cur_buf + 1) % AUD_BUFS;
            return;
        }
    }
    uint8_t tmp[AUD_SAMPLES];
    audio_mix_frame(a, tmp);
}

static void audio_shutdown(AudioState *a) {
    if (!a->active) return;
    waveOutReset(a->hwo);
    for (int i = 0; i < AUD_BUFS; i++) {
        waveOutUnprepareHeader(a->hwo, &a->hdr[i], sizeof(WAVEHDR));
    }
    waveOutClose(a->hwo);
    a->active = 0;
}

/* --- Keyboard & Mouse Helpers --- */
static uint32_t vk_to_keybit(WPARAM vk) {
    switch (vk) {
        case VK_UP:     case 'W': return KEY_UP;
        case VK_DOWN:   case 'S': return KEY_DOWN;
        case VK_LEFT:   case 'A': return KEY_LEFT;
        case VK_RIGHT:  case 'D': return KEY_RIGHT;
        case VK_SPACE:  case 'J': return KEY_SPACE;
        case VK_RETURN:           return KEY_ENTER;
        case VK_ESCAPE:           return KEY_ESC;
        case 'Z':       case 'K': return KEY_Z;
        case 'X':       case 'L': return KEY_X;
        case 'P':                 return KEY_P;
        default: return 0;
    }
}

static void push_key_event(VM *vm, uint32_t code) {
    int next = (vm->key_tail + 1) & 63;
    if (next != vm->key_head) {
        vm->key_fifo[vm->key_tail] = code;
        vm->key_tail = next;
    }
}

static void push_char_event(VM *vm, uint32_t ch) {
    int next = (vm->char_tail + 1) & 255;
    if (next != vm->char_head) {
        vm->char_fifo[vm->char_tail] = ch;
        vm->char_tail = next;
    }
}

static void update_mouse_pos(VM *vm, HWND hwnd, LPARAM lp) {
    int mx = (int)(short)LOWORD(lp);
    int my = (int)(short)HIWORD(lp);
    RECT rc;
    GetClientRect(hwnd, &rc);
    if (rc.right > 0 && rc.bottom > 0) {
        int dw = (int)vm->disp_w;
        int dh = (int)vm->disp_h;
        vm->mouse_x = (mx * dw) / rc.right;
        vm->mouse_y = (my * dh) / rc.bottom;
        if (vm->mouse_x < 0) vm->mouse_x = 0;
        if (vm->mouse_x >= dw) vm->mouse_x = dw - 1;
        if (vm->mouse_y < 0) vm->mouse_y = 0;
        if (vm->mouse_y >= dh) vm->mouse_y = dh - 1;
    }
}

static void gui_apply_mode_size(VM *vm) {
    if (!vm->hwnd) return;
    int sc = (vm->disp_w >= 1280) ? 1 : ((vm->disp_w >= 640) ? 2 : vm->scale);
    RECT rc = {0, 0, (int)vm->disp_w * sc, (int)vm->disp_h * sc};
    DWORD style = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX;
    AdjustWindowRect(&rc, style, FALSE);
    SetWindowPos(vm->hwnd, NULL, 0, 0, rc.right - rc.left, rc.bottom - rc.top,
                 SWP_NOMOVE | SWP_NOZORDER);
    char title[128];
    snprintf(title, sizeof(title), "ZeroStack ZS-32 v13.0 / ZeroOS 25.0 (%ux%u @ 60Hz, 8-Core SMP, 64MB RAM, AURA)",
             vm->disp_w, vm->disp_h);
    SetWindowTextA(vm->hwnd, title);
}

static LRESULT CALLBACK vm_wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_CLOSE:
        case WM_DESTROY:
            g_vm.win_closed = 1;
            g_vm.halted = 1;
            PostQuitMessage(0);
            return 0;
        case WM_SYSKEYDOWN: {
            if (wp == VK_TAB) {
                push_char_event(&g_vm, CH_ALTTAB);
                return 0;
            }
            break;
        }
        case WM_KEYDOWN: {
            uint32_t bit = vk_to_keybit(wp);
            if (bit) {
                if (!(g_vm.key_state & bit)) push_key_event(&g_vm, bit);
                g_vm.key_state |= bit;
            }
            if (wp == VK_UP)    push_char_event(&g_vm, CH_UP);
            if (wp == VK_DOWN)  push_char_event(&g_vm, CH_DOWN);
            if (wp == VK_LEFT)  push_char_event(&g_vm, CH_LEFT);
            if (wp == VK_RIGHT) push_char_event(&g_vm, CH_RIGHT);
            if (wp == VK_F5)    push_char_event(&g_vm, CH_F5);
            if (wp == VK_F6 || (wp == VK_TAB && (GetKeyState(VK_CONTROL) & 0x8000))) push_char_event(&g_vm, CH_ALTTAB);
            return 0;
        }
        case WM_KEYUP: {
            uint32_t bit = vk_to_keybit(wp);
            if (bit) g_vm.key_state &= ~bit;
            return 0;
        }
        case WM_CHAR: {
            uint32_t wch = (uint32_t)(wp & 0xFFFFu);
            if (wch == 3 || wch == 22 || wch == 13 || wch == 8 || wch == 9 || wch == 27 || (wch >= 32 && wch <= 126)) {
                push_char_event(&g_vm, wch);
            } else if (wch >= 0x80u && wch <= 0xFFFFu) {
                /* Release 157: Tagged 32-bit Unicode codepoint (zero collision with 0x80..0x9F CH_* keys!) */
                push_char_event(&g_vm, 0x01000000u | wch);
            }
            return 0;
        }
        case WM_MOUSEMOVE:
            update_mouse_pos(&g_vm, hwnd, lp);
            return 0;
        case WM_LBUTTONDOWN:
            update_mouse_pos(&g_vm, hwnd, lp);
            g_vm.mouse_btn |= 1u;
            SetCapture(hwnd);
            return 0;
        case WM_LBUTTONUP:
            update_mouse_pos(&g_vm, hwnd, lp);
            g_vm.mouse_btn &= ~1u;
            ReleaseCapture();
            return 0;
        case WM_RBUTTONDOWN:
            update_mouse_pos(&g_vm, hwnd, lp);
            g_vm.mouse_btn |= 2u;
            return 0;
        case WM_RBUTTONUP:
            update_mouse_pos(&g_vm, hwnd, lp);
            g_vm.mouse_btn &= ~2u;
            return 0;
        case WM_MOUSEWHEEL: {
            int32_t delta = (int32_t)(int16_t)HIWORD(wp);
            if (delta > 0)      g_vm.mouse_wheel += (delta + 60) / 120;
            else if (delta < 0) g_vm.mouse_wheel -= (-delta + 60) / 120;
            return 0;
        }
        case WM_KILLFOCUS:
            g_vm.key_state = 0;
            g_vm.mouse_btn = 0;
            return 0;
        case WM_PAINT: {
            PAINTSTRUCT ps;
            HDC hdc = BeginPaint(hwnd, &ps);
            BITMAPINFO bmi;
            memset(&bmi, 0, sizeof(bmi));
            bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
            bmi.bmiHeader.biWidth = (LONG)g_vm.disp_w;
            bmi.bmiHeader.biHeight = -(LONG)g_vm.disp_h;
            bmi.bmiHeader.biPlanes = 1;
            bmi.bmiHeader.biBitCount = 32;
            bmi.bmiHeader.biCompression = BI_RGB;
            RECT rc;
            GetClientRect(hwnd, &rc);
            StretchDIBits(hdc, 0, 0, rc.right, rc.bottom,
                          0, 0, (int)g_vm.disp_w, (int)g_vm.disp_h,
                          g_vm.ram + g_vm.disp_vram, &bmi, DIB_RGB_COLORS, SRCCOPY);
            EndPaint(hwnd, &ps);
            return 0;
        }
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

static int gui_init(VM *vm) {
    WNDCLASSW wc;
    memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = vm_wndproc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.lpszClassName = L"ZeroStackZS32";
    wc.hCursor = LoadCursorW(NULL, (LPCWSTR)IDC_ARROW);
    wc.hbrBackground = (HBRUSH)GetStockObject(BLACK_BRUSH);
    RegisterClassW(&wc);

    RECT rc = {0, 0, VRAM_W * vm->scale, VRAM_H * vm->scale};
    DWORD style = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX;
    AdjustWindowRect(&rc, style, FALSE);

    vm->hwnd = CreateWindowExW(0, L"ZeroStackZS32",
                               L"ZeroStack ZS-32 v14.0 HYPERION / ZeroOS 26.0 (16-Core MT+JIT, 512MB RAM, AURA HD)",
                               style, CW_USEDEFAULT, CW_USEDEFAULT,
                               rc.right - rc.left, rc.bottom - rc.top,
                               NULL, NULL, wc.hInstance, NULL);
    if (!vm->hwnd) return -1;
    ShowWindow(vm->hwnd, SW_SHOW);
    UpdateWindow(vm->hwnd);
    vm->hdc = GetDC(vm->hwnd);
    if (!vm->no_audio) audio_init(&vm->audio);
    return 0;
}

static void gui_present_and_sync(VM *vm) {
    MSG msg;
    while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    if (vm->win_closed) return;

    BITMAPINFO bmi;
    memset(&bmi, 0, sizeof(bmi));
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = (LONG)vm->disp_w;
    bmi.bmiHeader.biHeight = -(LONG)vm->disp_h;
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;

    RECT rc;
    GetClientRect(vm->hwnd, &rc);
    StretchDIBits(vm->hdc, 0, 0, rc.right, rc.bottom,
                  0, 0, (int)vm->disp_w, (int)vm->disp_h,
                  vm->ram + vm->disp_vram, &bmi, DIB_RGB_COLORS, SRCCOPY);

    audio_push_frame(&vm->audio);

    LARGE_INTEGER now;
    QueryPerformanceCounter(&now);
    double target_ticks = (double)vm->qpc_freq.QuadPart / 60.0;
    double elapsed = (double)(now.QuadPart - vm->qpc_last_frame.QuadPart);
    if (elapsed < target_ticks) {
        DWORD ms = (DWORD)((target_ticks - elapsed) * 1000.0 / (double)vm->qpc_freq.QuadPart);
        if (ms > 1) Sleep(ms - 1);
        do {
            QueryPerformanceCounter(&now);
        } while ((double)(now.QuadPart - vm->qpc_last_frame.QuadPart) < target_ticks);
    }
    vm->qpc_last_frame = now;
}

/* --- Serial Input with RAM-Pipe or multi-file chaining --- */
static int32_t ser_in_read(VM *vm) {
    if (vm->pipe_mode & 1u) {
        if (vm->pipe_in_pos >= vm->pipe_in_len) return -1;
        uint32_t addr = vm->pipe_in_addr + vm->pipe_in_pos;
        if (addr >= RAM_SIZE) return -1;
        vm->pipe_in_pos++;
        return (int32_t)vm->ram[addr];
    }
    for (;;) {
        if (!vm->ser_in) {
            if (vm->in_path_idx < vm->in_path_count) {
                vm->ser_in = fopen(vm->in_paths[vm->in_path_idx], "rb");
                if (!vm->ser_in) {
                    fprintf(stderr, "[zsvm] Cannot open input file: %s\n", vm->in_paths[vm->in_path_idx]);
                    vm->halted = 1;
                    vm->exit_code = 1;
                    return -1;
                }
                vm->in_path_idx++;
                vm->ser_in_owns = 1;
            } else {
                return -1;
            }
        }
        int c = fgetc(vm->ser_in);
        if (c != EOF) return (int32_t)(c & 0xFF);
        if (vm->ser_in_owns) {
            fclose(vm->ser_in);
            vm->ser_in = NULL;
            vm->ser_in_owns = 0;
            continue;
        }
        return -1;
    }
}

static void update_headless_inputs(VM *vm) {
    /* Keys */
    uint32_t prev = vm->key_state;
    uint32_t mask = 0;
    for (int i = 0; i < vm->key_script_count; i++) {
        if (vm->frame_count >= vm->key_scripts[i].start_frame &&
            vm->frame_count <= vm->key_scripts[i].end_frame) {
            mask |= vm->key_scripts[i].mask;
        }
    }
    vm->key_state = mask;
    uint32_t pressed = mask & ~prev;
    for (int b = 0; b < 16; b++) {
        if (pressed & (1u << b)) push_key_event(vm, 1u << b);
    }

    /* Mouse */
    uint32_t mbtn = 0;
    for (int i = 0; i < vm->mouse_script_count; i++) {
        if (vm->frame_count >= vm->mouse_scripts[i].start_frame &&
            vm->frame_count <= vm->mouse_scripts[i].end_frame) {
            vm->mouse_x = vm->mouse_scripts[i].x;
            vm->mouse_y = vm->mouse_scripts[i].y;
            mbtn |= vm->mouse_scripts[i].btn;
        }
    }
    vm->mouse_btn = mbtn;

    /* Typed text */
    for (int i = 0; i < vm->type_script_count; i++) {
        if (!vm->type_scripts[i].sent && vm->frame_count >= vm->type_scripts[i].frame) {
            vm->type_scripts[i].sent = 1;
            const char *s = vm->type_scripts[i].text;
            for (; *s; s++) {
                if (s[0] == '\\' && s[1] == 'n') {
                    push_char_event(vm, 13);
                    s++;
                } else if (s[0] == '\\' && s[1] == 'b') {
                    push_char_event(vm, 8);
                    s++;
                } else if (s[0] == '\\' && s[1] == 'e') {
                    push_char_event(vm, 27);
                    s++;
                } else if (s[0] == '\\' && s[1] == '5') {
                    push_char_event(vm, CH_F5);
                    s++;
                } else if (s[0] == '\\' && s[1] == 'c') {
                    push_char_event(vm, 3); /* Ctrl+C -> SIGINT! */
                    s++;
                } else if (s[0] == '\\' && s[1] == 'u') {
                    push_char_event(vm, CH_UP);
                    s++;
                } else if (s[0] == '\\' && s[1] == 'd') {
                    push_char_event(vm, CH_DOWN);
                    s++;
                } else if (s[0] == '\\' && s[1] == 'a') {
                    push_char_event(vm, CH_ALTTAB);
                    s++;
                } else {
                    push_char_event(vm, (uint8_t)*s);
                }
            }
        }
    }
}

/* --- Virtual NIC Helpers (Winsock2 Non-Blocking UDP + TCP Server) --- */
static int net_ensure_wsa(VM *vm) {
    if (vm->net_wsa_ok) return 1;
    WSADATA wsa;
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) return 0;
    vm->net_wsa_ok = 1;
    return 1;
}

static void net_init(VM *vm) {
    vm->net_sock = INVALID_SOCKET;
    vm->tcp_listen_sock = INVALID_SOCKET;
    vm->tcp_client_sock = INVALID_SOCKET;
    vm->tcpc_sock = INVALID_SOCKET;
    vm->tcpc_ip = 0x7F000001u;
    vm->tcpc_port = 8080u;
    vm->tcpc_err = 0;
    if (vm->net_port == 0) return; /* Internal loopback mode */
    if (!net_ensure_wsa(vm)) return;
    SOCKET s = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (s == INVALID_SOCKET) return;
    u_long nb = 1;
    ioctlsocket(s, FIONBIO, &nb);
    struct sockaddr_in sin;
    memset(&sin, 0, sizeof(sin));
    sin.sin_family = AF_INET;
    sin.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    sin.sin_port = htons((u_short)vm->net_port);
    if (bind(s, (struct sockaddr *)&sin, sizeof(sin)) != 0) {
        fprintf(stderr, "[zsvm] Warning: UDP bind 127.0.0.1:%u failed\n", vm->net_port);
        closesocket(s);
        return;
    }
    vm->net_sock = s;
}

static void tcp_close_client(VM *vm) {
    if (vm->tcp_client_sock != INVALID_SOCKET) {
        shutdown(vm->tcp_client_sock, SD_SEND);
        closesocket(vm->tcp_client_sock);
        vm->tcp_client_sock = INVALID_SOCKET;
    }
}

static void tcp_do_listen(VM *vm) {
    if (vm->tcp_listen_sock != INVALID_SOCKET) return;
    if (vm->tcp_port == 0) vm->tcp_port = 8080;
    if (!net_ensure_wsa(vm)) return;
    SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s == INVALID_SOCKET) return;
    BOOL reuse = TRUE;
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, (const char *)&reuse, sizeof(reuse));
    u_long nb = 1;
    ioctlsocket(s, FIONBIO, &nb);
    struct sockaddr_in sin;
    memset(&sin, 0, sizeof(sin));
    sin.sin_family = AF_INET;
    sin.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    sin.sin_port = htons((u_short)vm->tcp_port);
    if (bind(s, (struct sockaddr *)&sin, sizeof(sin)) != 0 || listen(s, 8) != 0) {
        fprintf(stderr, "[zsvm] Warning: TCP listen 127.0.0.1:%u failed\n", vm->tcp_port);
        closesocket(s);
        return;
    }
    vm->tcp_listen_sock = s;
}

static uint32_t tcp_poll_status(VM *vm) {
    if (vm->tcp_listen_sock == INVALID_SOCKET) return 0u;
    if (vm->tcp_client_sock == INVALID_SOCKET) {
        SOCKET c = accept(vm->tcp_listen_sock, NULL, NULL);
        if (c != INVALID_SOCKET) {
            u_long nb = 1;
            ioctlsocket(c, FIONBIO, &nb);
            vm->tcp_client_sock = c;
        }
    }
    uint32_t st = 1u;
    if (vm->tcp_client_sock != INVALID_SOCKET) {
        st |= 2u;
        u_long avail = 0;
        if (ioctlsocket(vm->tcp_client_sock, FIONREAD, &avail) == 0 && avail > 0) {
            st |= 4u;
        }
    }
    return st;
}

static void tcpc_close(VM *vm) {
    if (vm->tcpc_sock != INVALID_SOCKET) {
        shutdown(vm->tcpc_sock, SD_BOTH);
        closesocket(vm->tcpc_sock);
        vm->tcpc_sock = INVALID_SOCKET;
    }
}

static void tcpc_connect(VM *vm) {
    tcpc_close(vm);
    vm->tcpc_err = 1u;
    if (!net_ensure_wsa(vm)) return;
    SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s == INVALID_SOCKET) return;
    u_long nb = 1;
    ioctlsocket(s, FIONBIO, &nb);
    struct sockaddr_in sin;
    memset(&sin, 0, sizeof(sin));
    sin.sin_family = AF_INET;
    sin.sin_addr.s_addr = htonl(vm->tcpc_ip ? vm->tcpc_ip : INADDR_LOOPBACK);
    sin.sin_port = htons((u_short)(vm->tcpc_port ? vm->tcpc_port : 8080u));
    int rc = connect(s, (struct sockaddr *)&sin, sizeof(sin));
    if (rc != 0) {
        int err = WSAGetLastError();
        if (err != WSAEWOULDBLOCK && err != WSAEINPROGRESS) {
            closesocket(s);
            return;
        }
        fd_set wfds, efds;
        FD_ZERO(&wfds); FD_ZERO(&efds);
        FD_SET(s, &wfds); FD_SET(s, &efds);
        struct timeval tv;
        tv.tv_sec = 0;
        tv.tv_usec = 400000; /* 400 ms non-hanging connect timeout */
        int sel = select(0, NULL, &wfds, &efds, &tv);
        if (sel <= 0 || FD_ISSET(s, &efds) || !FD_ISSET(s, &wfds)) {
            closesocket(s);
            return;
        }
        int so_err = 0;
        int slen = (int)sizeof(so_err);
        if (getsockopt(s, SOL_SOCKET, SO_ERROR, (char *)&so_err, &slen) != 0 || so_err != 0) {
            closesocket(s);
            return;
        }
    }
    vm->tcpc_sock = s;
    vm->tcpc_err = 0u;
}

static uint32_t tcpc_poll_status(VM *vm) {
    uint32_t st = vm->tcpc_err ? 8u : 0u;
    if (vm->tcpc_sock != INVALID_SOCKET) {
        st |= 1u;
        u_long avail = 0;
        if (ioctlsocket(vm->tcpc_sock, FIONREAD, &avail) == 0 && avail > 0) {
            st |= 4u;
        }
    }
    return st;
}

static void net_shutdown(VM *vm) {
    tcpc_close(vm);
    tcp_close_client(vm);
    if (vm->tcp_listen_sock != INVALID_SOCKET) {
        closesocket(vm->tcp_listen_sock);
        vm->tcp_listen_sock = INVALID_SOCKET;
    }
    if (vm->net_sock != INVALID_SOCKET) {
        closesocket(vm->net_sock);
        vm->net_sock = INVALID_SOCKET;
    }
    if (vm->net_wsa_ok) {
        WSACleanup();
        vm->net_wsa_ok = 0;
    }
}

static void net_rx_push(VM *vm, const uint8_t *data, uint32_t len) {
    int nxt = (vm->net_rx_tail + 1) & (NET_RX_SLOTS - 1);
    if (nxt == vm->net_rx_head) return; /* RX ring full */
    if (len > NET_MAX_PKT) len = NET_MAX_PKT;
    memcpy(vm->net_rx_q[vm->net_rx_tail], data, len);
    vm->net_rx_len[vm->net_rx_tail] = len;
    vm->net_rx_tail = nxt;
}

static void net_poll_rx(VM *vm) {
    if (vm->net_sock == INVALID_SOCKET) return;
    uint8_t tmp[NET_MAX_PKT];
    for (int i = 0; i < 4; i++) {
        struct sockaddr_in from;
        int fromlen = sizeof(from);
        int n = recvfrom(vm->net_sock, (char *)tmp, NET_MAX_PKT, 0,
                         (struct sockaddr *)&from, &fromlen);
        if (n <= 0) break;
        net_rx_push(vm, tmp, (uint32_t)n);
    }
}

static void net_tx(VM *vm, const uint8_t *data, uint32_t len) {
    if (len == 0 || len > NET_MAX_PKT) return;
    if (vm->net_sock != INVALID_SOCKET && vm->net_peer > 0) {
        struct sockaddr_in dst;
        memset(&dst, 0, sizeof(dst));
        dst.sin_family = AF_INET;
        dst.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        dst.sin_port = htons((u_short)vm->net_peer);
        sendto(vm->net_sock, (const char *)data, (int)len, 0,
               (struct sockaddr *)&dst, sizeof(dst));
    } else {
        /* Internal loopback NIC */
        net_rx_push(vm, data, len);
    }
}

static inline void core_flush_tlb(VM *vm, Core *cpu) {
    memset(cpu->tlb_r, 0, sizeof(cpu->tlb_r));
    memset(cpu->tlb_w, 0, sizeof(cpu->tlb_w));
    cpu->tlb_gen = __atomic_load_n(&vm->tlb_global_gen, __ATOMIC_ACQUIRE);
}

static void step_core(VM *vm, Core *cpu, int max_steps);

static DWORD WINAPI ap_core_thread_fn(LPVOID arg) {
    ApThreadArg *a = (ApThreadArg *)arg;
    VM *vm = a->vm;
    Core *cpu = &vm->cores[a->core_id];
    while (!__atomic_load_n(&vm->halted, __ATOMIC_RELAXED)) {
        if (!__atomic_load_n(&cpu->active, __ATOMIC_ACQUIRE)) {
            Sleep(1);
            continue;
        }
        step_core(vm, cpu, 16384);
        if (cpu->idle_hint) {
            cpu->idle_hint = 0;
            if (cpu->irq_enable && cpu->irq_period > 0) {
                cpu->irq_counter = cpu->irq_period;
            }
            Sleep(1);
        }
    }
    return 0;
}

static void ensure_ap_thread(VM *vm, int cid) {
    if (!vm->use_mt || cid < 1 || cid >= MAX_CORES) return;
    if (!vm->ap_threads[cid]) {
        vm->ap_args[cid].vm = vm;
        vm->ap_args[cid].core_id = cid;
        vm->ap_threads[cid] = CreateThread(NULL, 0, ap_core_thread_fn, &vm->ap_args[cid], 0, NULL);
    }
}

/* --- HCR-002: Lock-Free Async Hardware DNS + WinHTTP TLS Client --- */
static uint32_t hcr2_dns_host_addr = 0, hcr2_dns_ip = 0;
static volatile int hcr2_dns_status = 0;

static uint32_t hcr2_http_url_addr = 0, hcr2_http_body_addr = 0, hcr2_http_body_len = 0;
static uint32_t hcr2_http_hdr_addr = 0, hcr2_http_resp_addr = 0, hcr2_http_resp_cap = 0;
static uint32_t hcr2_http_code = 0, hcr2_http_resp_len = 0;
static int hcr2_http_is_post = 0;
static volatile int hcr2_http_status = 0;

static DWORD WINAPI hcr2_dns_worker(LPVOID arg) {
    VM *vm = (VM *)arg;
    WSADATA wsa;
    WSAStartup(MAKEWORD(2, 2), &wsa);
    char host[256];
    memset(host, 0, sizeof(host));
    if (hcr2_dns_host_addr < RAM_SIZE) {
        size_t maxn = RAM_SIZE - hcr2_dns_host_addr;
        if (maxn > 255) maxn = 255;
        for (size_t i = 0; i < maxn; i++) {
            char c = (char)vm->ram[hcr2_dns_host_addr + i];
            host[i] = c;
            if (c == 0) break;
        }
    }
    struct addrinfo hints, *res = NULL;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_STREAM;
    if (host[0] && getaddrinfo(host, NULL, &hints, &res) == 0 && res) {
        struct sockaddr_in *sin = (struct sockaddr_in *)res->ai_addr;
        uint8_t *b = (uint8_t *)&sin->sin_addr;
        hcr2_dns_ip = ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | (uint32_t)b[3];
        freeaddrinfo(res);
        __atomic_store_n(&hcr2_dns_status, 2, __ATOMIC_RELEASE);
    } else {
        if (res) freeaddrinfo(res);
        hcr2_dns_ip = 0;
        __atomic_store_n(&hcr2_dns_status, 3, __ATOMIC_RELEASE);
    }
    return 0;
}

static DWORD WINAPI hcr2_http_worker(LPVOID arg) {
    VM *vm = (VM *)arg;
    char url[512];
    memset(url, 0, sizeof(url));
    if (hcr2_http_url_addr < RAM_SIZE) {
        size_t maxn = RAM_SIZE - hcr2_http_url_addr;
        if (maxn > 511) maxn = 511;
        for (size_t i = 0; i < maxn; i++) {
            char c = (char)vm->ram[hcr2_http_url_addr + i];
            url[i] = c;
            if (c == 0) break;
        }
    }
    wchar_t wurl[512], whost[256], wpath[512];
    MultiByteToWideChar(CP_UTF8, 0, url, -1, wurl, 512);
    URL_COMPONENTS uc;
    memset(&uc, 0, sizeof(uc));
    uc.dwStructSize = sizeof(uc);
    uc.lpszHostName = whost; uc.dwHostNameLength = 256;
    uc.lpszUrlPath  = wpath; uc.dwUrlPathLength  = 512;
    if (!WinHttpCrackUrl(wurl, 0, 0, &uc)) {
        __atomic_store_n(&hcr2_http_status, 3, __ATOMIC_RELEASE);
        return 0;
    }
    HINTERNET hSess = WinHttpOpen(L"ZeroOS-MERIDIAN/1.0", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!hSess) { __atomic_store_n(&hcr2_http_status, 3, __ATOMIC_RELEASE); return 0; }
    WinHttpSetTimeouts(hSess, 8000, 8000, 10000, 10000);
    HINTERNET hConn = WinHttpConnect(hSess, whost, uc.nPort, 0);
    if (!hConn) { WinHttpCloseHandle(hSess); __atomic_store_n(&hcr2_http_status, 3, __ATOMIC_RELEASE); return 0; }
    DWORD flags = (uc.nScheme == INTERNET_SCHEME_HTTPS) ? WINHTTP_FLAG_SECURE : 0;
    const wchar_t *verb = hcr2_http_is_post ? L"POST" : L"GET";
    HINTERNET hReq = WinHttpOpenRequest(hConn, verb, wpath[0] ? wpath : L"/", NULL, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, flags);
    if (!hReq) { WinHttpCloseHandle(hConn); WinHttpCloseHandle(hSess); __atomic_store_n(&hcr2_http_status, 3, __ATOMIC_RELEASE); return 0; }

    if (hcr2_http_hdr_addr != 0 && hcr2_http_hdr_addr < RAM_SIZE) {
        char hdr[512]; memset(hdr, 0, sizeof(hdr));
        size_t hn = RAM_SIZE - hcr2_http_hdr_addr; if (hn > 511) hn = 511;
        for (size_t i = 0; i < hn; i++) { hdr[i] = (char)vm->ram[hcr2_http_hdr_addr + i]; if (!hdr[i]) break; }
        if (hdr[0]) {
            wchar_t whdr[512];
            MultiByteToWideChar(CP_UTF8, 0, hdr, -1, whdr, 512);
            WinHttpAddRequestHeaders(hReq, whdr, (DWORD)-1, WINHTTP_ADDREQ_FLAG_ADD);
        }
    }

    LPVOID body_ptr = WINHTTP_NO_REQUEST_DATA;
    DWORD  body_len = 0;
    if (hcr2_http_is_post && hcr2_http_body_addr != 0 && hcr2_http_body_len > 0 &&
        (uint64_t)hcr2_http_body_addr + hcr2_http_body_len <= RAM_SIZE) {
        body_ptr = (LPVOID)(vm->ram + hcr2_http_body_addr);
        body_len = (DWORD)hcr2_http_body_len;
        WinHttpAddRequestHeaders(hReq, L"Content-Type: application/json\r\n", (DWORD)-1, WINHTTP_ADDREQ_FLAG_ADD);
    }

    BOOL ok = WinHttpSendRequest(hReq, WINHTTP_NO_ADDITIONAL_HEADERS, 0, body_ptr, body_len, body_len, 0)
           && WinHttpReceiveResponse(hReq, NULL);
    if (!ok) {
        WinHttpCloseHandle(hReq); WinHttpCloseHandle(hConn); WinHttpCloseHandle(hSess);
        __atomic_store_n(&hcr2_http_status, 3, __ATOMIC_RELEASE);
        return 0;
    }

    DWORD status_code = 0, sc_sz = sizeof(status_code);
    WinHttpQueryHeaders(hReq, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &status_code, &sc_sz, WINHTTP_NO_HEADER_INDEX);
    hcr2_http_code = (uint32_t)status_code;

    uint32_t total = 0;
    uint32_t cap = hcr2_http_resp_cap;
    if (hcr2_http_resp_addr < RAM_SIZE && (uint64_t)hcr2_http_resp_addr + cap > RAM_SIZE) {
        cap = (uint32_t)(RAM_SIZE - hcr2_http_resp_addr);
    }
    if (hcr2_http_resp_addr < RAM_SIZE && cap > 0) {
        for (;;) {
            DWORD avail = 0;
            if (!WinHttpQueryDataAvailable(hReq, &avail) || avail == 0) break;
            uint32_t space = (total < cap) ? (cap - total) : 0;
            if (space == 0) break;
            DWORD to_read = (avail < space) ? avail : space;
            DWORD got = 0;
            if (!WinHttpReadData(hReq, vm->ram + hcr2_http_resp_addr + total, to_read, &got) || got == 0) break;
            total += (uint32_t)got;
        }
        if (total < cap) vm->ram[hcr2_http_resp_addr + total] = 0;
    }
    hcr2_http_resp_len = total;
    WinHttpCloseHandle(hReq); WinHttpCloseHandle(hConn); WinHttpCloseHandle(hSess);
    __atomic_store_n(&hcr2_http_status, 2, __ATOMIC_RELEASE);
    return 0;
}

/* --- HCR-004: 8-Ch FM/DSP Synthesizer + 16-Band Spectrum + Host Clipboard --- */
typedef struct { uint32_t freq, ctrl, fm_mod; } Hcr4DspCh;
static Hcr4DspCh hcr4_dsp_ch[8];
static uint32_t  hcr4_dsp_sel = 0, hcr4_dsp_fx = 0x000000FFu, hcr4_dsp_spec_idx = 0;
static uint32_t  hcr4_clip_addr = 0, hcr4_clip_cap = 0, hcr4_clip_len = 0;
static char      hcr4_clip_shadow[4096];
static uint32_t  hcr4_clip_shadow_len = 0;

static uint32_t hcr4_dsp_calc_band(int b) {
    static const uint32_t centers[16] = {
        60, 90, 130, 190, 270, 380, 520, 720,
        1000, 1400, 1900, 2600, 3500, 4700, 6200, 8000
    };
    uint32_t sum = 0;
    for (int ch = 0; ch < 8; ch++) {
        uint32_t ctrl = hcr4_dsp_ch[ch].ctrl;
        uint32_t freq = hcr4_dsp_ch[ch].freq;
        if ((ctrl & 1u) == 0 || freq == 0) continue;
        uint32_t vol = (ctrl >> 8) & 0xFFu;
        if (vol == 0) continue;
        uint32_t wave = (ctrl >> 1) & 7u;
        uint32_t fm_depth = (hcr4_dsp_ch[ch].fm_mod >> 8) & 0xFFu;
        int fb = 0;
        uint32_t best_d = 0xFFFFFFFFu;
        for (int k = 0; k < 16; k++) {
            uint32_t d = (freq > centers[k]) ? (freq - centers[k]) : (centers[k] - freq);
            if (d < best_d) { best_d = d; fb = k; }
        }
        int dist = b - fb;
        if (dist == 0) sum += vol;
        else if (dist == 1 || dist == -1) sum += (vol >> 1);
        else if (dist == 2 && (wave == 1 || wave == 2 || wave == 5)) sum += (vol >> 2) + (fm_depth >> 3);
        else if (dist == 3 && (wave == 2 || wave == 5 || fm_depth > 32)) sum += (vol >> 3) + (fm_depth >> 4);
        if (wave == 4) sum += (vol >> 3); /* Noise broadband energy */
    }
    uint32_t lpf = hcr4_dsp_fx & 0xFFu;
    if (b >= 10 && lpf < 200u) sum = (sum * (lpf + 56u)) / 256u;
    return (sum > 255u) ? 255u : sum;
}

/* --- HCR-005: Hardware 2D AA Rounded-Rect & Real Frosted-Glass Blur DMA --- */
static uint32_t hcr5_fb = 0, hcr5_stride = 1280, hcr5_x = 0, hcr5_y = 0;
static uint32_t hcr5_w = 0, hcr5_h = 0, hcr5_radius = 6, hcr5_color = 0xC00C1A32u;

static inline float hcr5_sdf_rrect(float px, float py, float hw, float hh, float r) {
    float qx = fabsf(px) - (hw - r);
    float qy = fabsf(py) - (hh - r);
    float ox = qx > 0.0f ? qx : 0.0f;
    float oy = qy > 0.0f ? qy : 0.0f;
    float m  = qx > qy ? qx : qy;
    return sqrtf(ox * ox + oy * oy) + (m < 0.0f ? m : 0.0f) - r;
}

static inline uint32_t hcr5_blend(uint32_t dst, uint32_t src_rgb, uint32_t a) {
    if (a == 0u) return dst;
    if (a >= 255u) return src_rgb & 0x00FFFFFFu;
    uint32_t ia = 255u - a;
    uint32_t r = (((src_rgb >> 16) & 0xFFu) * a + ((dst >> 16) & 0xFFu) * ia) / 255u;
    uint32_t g = (((src_rgb >> 8)  & 0xFFu) * a + ((dst >> 8)  & 0xFFu) * ia) / 255u;
    uint32_t b = ((src_rgb         & 0xFFu) * a + (dst         & 0xFFu) * ia) / 255u;
    return (r << 16) | (g << 8) | b;
}

static void hcr5_exec_gfx2(VM *vm, uint32_t cmd) {
    if (hcr5_stride == 0 || hcr5_w == 0 || hcr5_h == 0 || hcr5_w > 1920 || hcr5_h > 1080) return;
    uint64_t end_off = (uint64_t)hcr5_fb + ((uint64_t)(hcr5_y + hcr5_h) * hcr5_stride) * 4u;
    if (end_off > RAM_SIZE) return;
    uint32_t *fb = (uint32_t *)(vm->ram + hcr5_fb);
    uint32_t alpha = (hcr5_color >> 24) & 0xFFu;
    if (alpha == 0u && (cmd == 1u || cmd == 3u)) alpha = 255u;
    uint32_t rgb = hcr5_color & 0x00FFFFFFu;
    float hw = 0.5f * (float)hcr5_w;
    float hh = 0.5f * (float)hcr5_h;
    float r = (float)hcr5_radius;
    if (r > hw) r = hw;
    if (r > hh) r = hh;

    if (cmd == 1u || cmd == 3u) {
        for (uint32_t dy = 0; dy < hcr5_h; dy++) {
            uint32_t *row = fb + (size_t)(hcr5_y + dy) * hcr5_stride + hcr5_x;
            float py = ((float)dy + 0.5f) - hh;
            for (uint32_t dx = 0; dx < hcr5_w; dx++) {
                float px = ((float)dx + 0.5f) - hw;
                float d = hcr5_sdf_rrect(px, py, hw, hh, r);
                float cov = 0.0f;
                if (cmd == 1u) {
                    cov = 0.5f - d;
                } else {
                    float bd = fabsf(d + 0.5f);
                    cov = 1.0f - bd;
                }
                if (cov <= 0.0f) continue;
                if (cov > 1.0f) cov = 1.0f;
                uint32_t ea = (uint32_t)(cov * (float)alpha + 0.5f);
                row[dx] = hcr5_blend(row[dx], rgb, ea);
            }
        }
    } else if (cmd == 2u) {
        int br = (int)hcr5_radius;
        if (br < 1) br = 1;
        if (br > 12) br = 12;
        float cr = (float)(br < 10 ? br : 10);
        if (cr > hw) cr = hw;
        if (cr > hh) cr = hh;
        size_t npix = (size_t)hcr5_w * hcr5_h;
        uint32_t *tmp = (uint32_t *)malloc(npix * 4u);
        uint32_t *out = (uint32_t *)malloc(npix * 4u);
        if (!tmp || !out) { free(tmp); free(out); return; }
        /* Pass 1: Horizontal box blur */
        for (uint32_t dy = 0; dy < hcr5_h; dy++) {
            uint32_t *row = fb + (size_t)(hcr5_y + dy) * hcr5_stride + hcr5_x;
            for (uint32_t dx = 0; dx < hcr5_w; dx++) {
                uint32_t sr = 0, sg = 0, sb = 0, cnt = 0;
                int x0 = (int)dx - br; if (x0 < 0) x0 = 0;
                int x1 = (int)dx + br; if (x1 >= (int)hcr5_w) x1 = (int)hcr5_w - 1;
                for (int xx = x0; xx <= x1; xx++) {
                    uint32_t p = row[xx];
                    sr += (p >> 16) & 0xFFu; sg += (p >> 8) & 0xFFu; sb += p & 0xFFu; cnt++;
                }
                tmp[(size_t)dy * hcr5_w + dx] = ((sr / cnt) << 16) | ((sg / cnt) << 8) | (sb / cnt);
            }
        }
        /* Pass 2: Vertical box blur */
        for (uint32_t dy = 0; dy < hcr5_h; dy++) {
            int y0 = (int)dy - br; if (y0 < 0) y0 = 0;
            int y1 = (int)dy + br; if (y1 >= (int)hcr5_h) y1 = (int)hcr5_h - 1;
            for (uint32_t dx = 0; dx < hcr5_w; dx++) {
                uint32_t sr = 0, sg = 0, sb = 0, cnt = 0;
                for (int yy = y0; yy <= y1; yy++) {
                    uint32_t p = tmp[(size_t)yy * hcr5_w + dx];
                    sr += (p >> 16) & 0xFFu; sg += (p >> 8) & 0xFFu; sb += p & 0xFFu; cnt++;
                }
                out[(size_t)dy * hcr5_w + dx] = ((sr / cnt) << 16) | ((sg / cnt) << 8) | (sb / cnt);
            }
        }
        /* Composite blurred + glass tint clipped to AA rounded corners */
        for (uint32_t dy = 0; dy < hcr5_h; dy++) {
            uint32_t *row = fb + (size_t)(hcr5_y + dy) * hcr5_stride + hcr5_x;
            float py = ((float)dy + 0.5f) - hh;
            for (uint32_t dx = 0; dx < hcr5_w; dx++) {
                float px = ((float)dx + 0.5f) - hw;
                float d = hcr5_sdf_rrect(px, py, hw, hh, cr);
                float cov = 0.5f - d;
                if (cov <= 0.0f) continue;
                if (cov > 1.0f) cov = 1.0f;
                uint32_t blurred = out[(size_t)dy * hcr5_w + dx];
                uint32_t tinted = hcr5_blend(blurred, rgb, alpha);
                uint32_t ca = (uint32_t)(cov * 255.0f + 0.5f);
                row[dx] = hcr5_blend(row[dx], tinted, ca);
            }
        }
        free(tmp); free(out);
    }
}

/* --- HCR-006: Hardware 2D Anti-Aliased Multi-Size Vector Font Rasterizer (GLYPH) --- */
static uint32_t hcr6_fb = 0, hcr6_stride = 1280, hcr6_x = 0, hcr6_y = 0;
static uint32_t hcr6_size = 16, hcr6_color = 0xFFFFFFFFu, hcr6_str_addr = 0, hcr6_out_w = 0;
static HDC      hcr6_dc = NULL;
static HBITMAP  hcr6_bmp = NULL;
static uint32_t *hcr6_bits = NULL;
#define HCR6_DIB_W 1280
#define HCR6_DIB_H 96

static void hcr6_ensure_dc(void) {
    if (hcr6_dc) return;
    hcr6_dc = CreateCompatibleDC(NULL);
    BITMAPINFO bi;
    memset(&bi, 0, sizeof(bi));
    bi.bmiHeader.biSize        = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth       = HCR6_DIB_W;
    bi.bmiHeader.biHeight      = -HCR6_DIB_H; /* top-down */
    bi.bmiHeader.biPlanes      = 1;
    bi.bmiHeader.biBitCount    = 32;
    bi.bmiHeader.biCompression = BI_RGB;
    hcr6_bmp = CreateDIBSection(hcr6_dc, &bi, DIB_RGB_COLORS, (void **)&hcr6_bits, NULL, 0);
    SelectObject(hcr6_dc, hcr6_bmp);
    SetBkMode(hcr6_dc, TRANSPARENT);
    SetTextColor(hcr6_dc, RGB(255, 255, 255));
}

static void hcr6_exec_glyph(VM *vm, uint32_t cmd) {
    if (cmd != 1u && cmd != 2u) return;
    if (hcr6_str_addr >= RAM_SIZE) { hcr6_out_w = 0; return; }
    char sbuf[512];
    memset(sbuf, 0, sizeof(sbuf));
    size_t maxn = RAM_SIZE - hcr6_str_addr;
    if (maxn > 511) maxn = 511;
    for (size_t i = 0; i < maxn; i++) {
        char c = (char)vm->ram[hcr6_str_addr + i];
        sbuf[i] = c;
        if (!c) break;
    }
    if (!sbuf[0]) { hcr6_out_w = 0; return; }
    wchar_t wbuf[512];
    int wlen = MultiByteToWideChar(CP_UTF8, 0, sbuf, -1, wbuf, 512);
    if (wlen <= 1) { hcr6_out_w = 0; return; }
    wlen--; /* exclude NUL */

    int px_h = (int)(hcr6_size & 0xFFu);
    if (px_h < 10) px_h = 10;
    if (px_h > 64) px_h = 64;
    int bold = (hcr6_size & (1u << 16)) ? FW_BOLD : FW_NORMAL;
    int has_non_ascii = 0;
    for (int i = 0; i < wlen; i++) {
        if (wbuf[i] >= 0x80) { has_non_ascii = 1; break; }
    }
    const wchar_t *face = has_non_ascii ? L"Microsoft YaHei UI"
                        : ((hcr6_size & (1u << 17)) ? L"Consolas" : L"Segoe UI");

    hcr6_ensure_dc();
    HFONT hf = CreateFontW(-px_h, 0, 0, 0, bold, FALSE, FALSE, FALSE,
                           DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                           ANTIALIASED_QUALITY, DEFAULT_PITCH | FF_DONTCARE, face);
    HFONT oldf = (HFONT)SelectObject(hcr6_dc, hf);
    SIZE sz;
    memset(&sz, 0, sizeof(sz));
    GetTextExtentPoint32W(hcr6_dc, wbuf, wlen, &sz);
    hcr6_out_w = (uint32_t)(sz.cx > 0 ? sz.cx : 0);

    if (cmd == 1u && hcr6_stride > 0 && hcr6_out_w > 0 && hcr6_bits) {
        int draw_w = sz.cx + 4; if (draw_w > HCR6_DIB_W) draw_w = HCR6_DIB_W;
        int draw_h = sz.cy + 4; if (draw_h > HCR6_DIB_H) draw_h = HCR6_DIB_H;
        for (int dy = 0; dy < draw_h; dy++) {
            memset(hcr6_bits + (size_t)dy * HCR6_DIB_W, 0, (size_t)draw_w * 4u);
        }
        TextOutW(hcr6_dc, 0, 0, wbuf, wlen);
        GdiFlush();

        uint32_t alpha = (hcr6_color >> 24) & 0xFFu;
        if (alpha == 0u) alpha = 255u;
        uint32_t rgb = hcr6_color & 0x00FFFFFFu;

        uint32_t *fb = (uint32_t *)(vm->ram + hcr6_fb);
        for (int dy = 0; dy < draw_h; dy++) {
            uint32_t ty = hcr6_y + (uint32_t)dy;
            uint64_t row_end = (uint64_t)hcr6_fb + ((uint64_t)(ty + 1u) * hcr6_stride) * 4u;
            if (row_end > RAM_SIZE) break;
            uint32_t *dst_row = fb + (size_t)ty * hcr6_stride;
            uint32_t *src_row = hcr6_bits + (size_t)dy * HCR6_DIB_W;
            for (int dx = 0; dx < draw_w; dx++) {
                uint32_t tx = hcr6_x + (uint32_t)dx;
                if (tx >= hcr6_stride) break;
                uint32_t cov = src_row[dx] & 0xFFu; /* white text on black => B/G/R = AA coverage */
                if (cov == 0u) continue;
                uint32_t ea = (cov * alpha + 127u) / 255u;
                dst_row[tx] = hcr5_blend(dst_row[tx], rgb, ea);
            }
        }
    }
    SelectObject(hcr6_dc, oldf);
    DeleteObject(hf);
}

/* --- HCR-007: Hardware PNG/JPEG/GIF/BMP Image Decoder & Scaler (IMGDEC via GDI+) --- */
static uint32_t hcr7_src_addr = 0, hcr7_src_len = 0, hcr7_dst_addr = 0;
static uint32_t hcr7_max_w = 0, hcr7_max_h = 0, hcr7_out_w = 0, hcr7_out_h = 0, hcr7_status = 0;

typedef struct { uint32_t GdiplusVersion; void *DebugEventCallback; int SuppressBackgroundThread; int SuppressExternalCodecs; } Hcr7GpStartupInput;
typedef int (__stdcall *PFN_GdiplusStartup)(ULONG_PTR *, const Hcr7GpStartupInput *, void *);
typedef int (__stdcall *PFN_GdipCreateBitmapFromStream)(void *, void **);
typedef int (__stdcall *PFN_GdipGetImageWidth)(void *, uint32_t *);
typedef int (__stdcall *PFN_GdipGetImageHeight)(void *, uint32_t *);
typedef int (__stdcall *PFN_GdipCreateBitmapFromScan0)(int, int, int, int, uint8_t *, void **);
typedef int (__stdcall *PFN_GdipGetImageGraphicsContext)(void *, void **);
typedef int (__stdcall *PFN_GdipSetInterpolationMode)(void *, int);
typedef int (__stdcall *PFN_GdipDrawImageRectI)(void *, void *, int, int, int, int);
typedef int (__stdcall *PFN_GdipDeleteGraphics)(void *);
typedef int (__stdcall *PFN_GdipDisposeImage)(void *);
typedef HRESULT (__stdcall *PFN_CreateStreamOnHGlobal)(HGLOBAL, BOOL, void **);

static int hcr7_gp_ready = 0;
static PFN_GdipCreateBitmapFromStream  pGdipCreateBitmapFromStream = NULL;
static PFN_GdipGetImageWidth           pGdipGetImageWidth = NULL;
static PFN_GdipGetImageHeight          pGdipGetImageHeight = NULL;
static PFN_GdipCreateBitmapFromScan0   pGdipCreateBitmapFromScan0 = NULL;
static PFN_GdipGetImageGraphicsContext pGdipGetImageGraphicsContext = NULL;
static PFN_GdipSetInterpolationMode    pGdipSetInterpolationMode = NULL;
static PFN_GdipDrawImageRectI          pGdipDrawImageRectI = NULL;
static PFN_GdipDeleteGraphics          pGdipDeleteGraphics = NULL;
static PFN_GdipDisposeImage            pGdipDisposeImage = NULL;
static PFN_CreateStreamOnHGlobal       pCreateStreamOnHGlobal = NULL;

static int hcr7_init_gdiplus(void) {
    if (hcr7_gp_ready) return 1;
    HMODULE hOle = LoadLibraryA("ole32.dll");
    HMODULE hGp  = LoadLibraryA("gdiplus.dll");
    if (!hOle || !hGp) return 0;
    pCreateStreamOnHGlobal       = (PFN_CreateStreamOnHGlobal)(void *)GetProcAddress(hOle, "CreateStreamOnHGlobal");
    PFN_GdiplusStartup pStartup  = (PFN_GdiplusStartup)(void *)GetProcAddress(hGp, "GdiplusStartup");
    pGdipCreateBitmapFromStream  = (PFN_GdipCreateBitmapFromStream)(void *)GetProcAddress(hGp, "GdipCreateBitmapFromStream");
    pGdipGetImageWidth           = (PFN_GdipGetImageWidth)(void *)GetProcAddress(hGp, "GdipGetImageWidth");
    pGdipGetImageHeight          = (PFN_GdipGetImageHeight)(void *)GetProcAddress(hGp, "GdipGetImageHeight");
    pGdipCreateBitmapFromScan0   = (PFN_GdipCreateBitmapFromScan0)(void *)GetProcAddress(hGp, "GdipCreateBitmapFromScan0");
    pGdipGetImageGraphicsContext = (PFN_GdipGetImageGraphicsContext)(void *)GetProcAddress(hGp, "GdipGetImageGraphicsContext");
    pGdipSetInterpolationMode    = (PFN_GdipSetInterpolationMode)(void *)GetProcAddress(hGp, "GdipSetInterpolationMode");
    pGdipDrawImageRectI          = (PFN_GdipDrawImageRectI)(void *)GetProcAddress(hGp, "GdipDrawImageRectI");
    pGdipDeleteGraphics          = (PFN_GdipDeleteGraphics)(void *)GetProcAddress(hGp, "GdipDeleteGraphics");
    pGdipDisposeImage            = (PFN_GdipDisposeImage)(void *)GetProcAddress(hGp, "GdipDisposeImage");
    if (!pCreateStreamOnHGlobal || !pStartup || !pGdipCreateBitmapFromStream || !pGdipGetImageWidth ||
        !pGdipGetImageHeight || !pGdipCreateBitmapFromScan0 || !pGdipGetImageGraphicsContext ||
        !pGdipDrawImageRectI || !pGdipDeleteGraphics || !pGdipDisposeImage) return 0;
    ULONG_PTR tok = 0;
    Hcr7GpStartupInput inp = { 1, NULL, 0, 0 };
    if (pStartup(&tok, &inp, NULL) != 0) return 0;
    hcr7_gp_ready = 1;
    return 1;
}

static void hcr7_exec_imgdec(VM *vm, uint32_t cmd) {
    hcr7_out_w = 0; hcr7_out_h = 0; hcr7_status = 2;
    if (cmd != 1u && cmd != 2u) return;
    if (hcr7_src_len == 0 || hcr7_src_len > (16u * 1024u * 1024u)) return;
    if ((uint64_t)hcr7_src_addr + hcr7_src_len > RAM_SIZE) return;
    if (!hcr7_init_gdiplus()) return;

    HGLOBAL hMem = GlobalAlloc(GMEM_MOVEABLE, hcr7_src_len);
    if (!hMem) return;
    void *pBuf = GlobalLock(hMem);
    if (!pBuf) { GlobalFree(hMem); return; }
    memcpy(pBuf, vm->ram + hcr7_src_addr, hcr7_src_len);
    GlobalUnlock(hMem);

    void *pStream = NULL;
    if (FAILED(pCreateStreamOnHGlobal(hMem, TRUE, &pStream)) || !pStream) {
        GlobalFree(hMem); return;
    }
    void *srcBmp = NULL;
    if (pGdipCreateBitmapFromStream(pStream, &srcBmp) != 0 || !srcBmp) {
        ((void (__stdcall *)(void *))(*(void ***)pStream)[2])(pStream); /* IStream::Release */
        return;
    }
    uint32_t orig_w = 0, orig_h = 0;
    pGdipGetImageWidth(srcBmp, &orig_w);
    pGdipGetImageHeight(srcBmp, &orig_h);
    if (orig_w == 0 || orig_h == 0) {
        pGdipDisposeImage(srcBmp);
        ((void (__stdcall *)(void *))(*(void ***)pStream)[2])(pStream);
        return;
    }
    if (cmd == 2u) {
        hcr7_out_w = orig_w; hcr7_out_h = orig_h; hcr7_status = 1;
    } else {
        uint32_t ow = (hcr7_max_w > 0) ? hcr7_max_w : orig_w;
        uint32_t oh = (hcr7_max_h > 0) ? hcr7_max_h : orig_h;
        if (ow > 1920u) ow = 1920u;
        if (oh > 1080u) oh = 1080u;
        if ((uint64_t)hcr7_dst_addr + (uint64_t)ow * oh * 4u <= RAM_SIZE) {
            uint8_t *dst_ptr = vm->ram + hcr7_dst_addr;
            memset(dst_ptr, 0, (size_t)ow * oh * 4u);
            void *dstBmp = NULL;
            if (pGdipCreateBitmapFromScan0((int)ow, (int)oh, (int)(ow * 4u), 0x0026200A, dst_ptr, &dstBmp) == 0 && dstBmp) {
                void *gfx = NULL;
                if (pGdipGetImageGraphicsContext(dstBmp, &gfx) == 0 && gfx) {
                    if (pGdipSetInterpolationMode) pGdipSetInterpolationMode(gfx, 7);
                    pGdipDrawImageRectI(gfx, srcBmp, 0, 0, (int)ow, (int)oh);
                    pGdipDeleteGraphics(gfx);
                    uint32_t *px = (uint32_t *)dst_ptr;
                    size_t np = (size_t)ow * oh;
                    for (size_t i = 0; i < np; i++) px[i] &= 0x00FFFFFFu;
                    hcr7_out_w = ow; hcr7_out_h = oh; hcr7_status = 1;
                }
                pGdipDisposeImage(dstBmp);
            }
        }
    }
    pGdipDisposeImage(srcBmp);
    ((void (__stdcall *)(void *))(*(void ***)pStream)[2])(pStream);
}

/* --- HCR-008: Hardware Batch 3D GPU Gouraud Triangle Rasterizer + 32-bit Z-Buffer --- */
static uint32_t hcr8_fb = 0, hcr8_zbuf = 0, hcr8_w = 0, hcr8_h = 0, hcr8_stride = 0;
static uint32_t hcr8_clear_col = 0x00081020u, hcr8_vbuf = 0, hcr8_tri_cnt = 0, hcr8_pix_out = 0;

static void hcr8_draw_line(uint32_t *fb, uint32_t stride, int w, int h, int x0, int y0, int x1, int y1, uint32_t col, uint32_t *cnt) {
    int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    for (;;) {
        if (x0 >= 0 && x0 < w && y0 >= 0 && y0 < h) {
            fb[(size_t)y0 * stride + (size_t)x0] = col;
            (*cnt)++;
        }
        if (x0 == x1 && y0 == y1) break;
        int e2 = 2 * err;
        if (e2 >= dy) { err += dy; x0 += sx; }
        if (e2 <= dx) { err += dx; y0 += sy; }
    }
}

static void hcr8_exec_gpu3d(VM *vm, uint32_t cmd) {
    hcr8_pix_out = 0;
    uint32_t w = hcr8_w, h = hcr8_h;
    uint32_t stride = (hcr8_stride >= w && hcr8_stride > 0) ? hcr8_stride : w;
    if (w == 0 || h == 0 || w > 1920u || h > 1080u) return;
    if ((uint64_t)hcr8_fb + (uint64_t)h * stride * 4u > RAM_SIZE) return;
    uint32_t *fb = (uint32_t *)(vm->ram + hcr8_fb);
    int has_z = (hcr8_zbuf != 0 && ((uint64_t)hcr8_zbuf + (uint64_t)w * h * 4u <= RAM_SIZE));
    uint32_t *zb = has_z ? (uint32_t *)(vm->ram + hcr8_zbuf) : NULL;

    if (cmd == 1u) {
        uint32_t cc = hcr8_clear_col & 0x00FFFFFFu;
        for (uint32_t y = 0; y < h; y++) {
            uint32_t *row = fb + (size_t)y * stride;
            for (uint32_t x = 0; x < w; x++) row[x] = cc;
        }
        if (zb) {
            size_t nz = (size_t)w * h;
            for (size_t i = 0; i < nz; i++) zb[i] = 0xFFFFFFFFu;
        }
        hcr8_pix_out = w * h;
        return;
    }

    if (cmd != 2u && cmd != 3u) return;
    uint32_t ntri = hcr8_tri_cnt;
    if (ntri == 0 || ntri > 32768u) return;
    if ((uint64_t)hcr8_vbuf + (uint64_t)ntri * 36u > RAM_SIZE) return;
    const uint32_t *vb = (const uint32_t *)(vm->ram + hcr8_vbuf);
    uint32_t written = 0;

    for (uint32_t t = 0; t < ntri; t++) {
        const uint32_t *tv = vb + (size_t)t * 9u;
        int x0 = (int16_t)(tv[0] & 0xFFFFu), y0 = (int16_t)(tv[0] >> 16);
        uint32_t z0 = tv[1], c0 = tv[2];
        int x1 = (int16_t)(tv[3] & 0xFFFFu), y1 = (int16_t)(tv[3] >> 16);
        uint32_t z1 = tv[4], c1 = tv[5];
        int x2 = (int16_t)(tv[6] & 0xFFFFu), y2 = (int16_t)(tv[6] >> 16);
        uint32_t z2 = tv[7], c2 = tv[8];

        if (cmd == 3u) {
            uint32_t wc = c0 & 0x00FFFFFFu;
            hcr8_draw_line(fb, stride, (int)w, (int)h, x0, y0, x1, y1, wc, &written);
            hcr8_draw_line(fb, stride, (int)w, (int)h, x1, y1, x2, y2, wc, &written);
            hcr8_draw_line(fb, stride, (int)w, (int)h, x2, y2, x0, y0, wc, &written);
            continue;
        }

        int64_t area = (int64_t)(x1 - x0) * (y2 - y0) - (int64_t)(y1 - y0) * (x2 - x0);
        if (area == 0) continue;
        if (area < 0) {
            int tx = x1; x1 = x2; x2 = tx;
            int ty = y1; y1 = y2; y2 = ty;
            uint32_t tz = z1; z1 = z2; z2 = tz;
            uint32_t tc = c1; c1 = c2; c2 = tc;
            area = -area;
        }
        int minx = x0; if (x1 < minx) minx = x1; if (x2 < minx) minx = x2;
        int maxx = x0; if (x1 > maxx) maxx = x1; if (x2 > maxx) maxx = x2;
        int miny = y0; if (y1 < miny) miny = y1; if (y2 < miny) miny = y2;
        int maxy = y0; if (y1 > maxy) maxy = y1; if (y2 > maxy) maxy = y2;
        if (minx < 0) minx = 0;
        if (miny < 0) miny = 0;
        if (maxx >= (int)w) maxx = (int)w - 1;
        if (maxy >= (int)h) maxy = (int)h - 1;
        if (minx > maxx || miny > maxy) continue;

        float inv_a = 1.0f / (float)area;
        float r0 = (float)((c0 >> 16) & 0xFFu), g0 = (float)((c0 >> 8) & 0xFFu), b0 = (float)(c0 & 0xFFu);
        float r1 = (float)((c1 >> 16) & 0xFFu), g1 = (float)((c1 >> 8) & 0xFFu), b1 = (float)(c1 & 0xFFu);
        float r2 = (float)((c2 >> 16) & 0xFFu), g2 = (float)((c2 >> 8) & 0xFFu), b2 = (float)(c2 & 0xFFu);
        float fz0 = (float)z0, fz1 = (float)z1, fz2 = (float)z2;

        for (int py = miny; py <= maxy; py++) {
            uint32_t *frow = fb + (size_t)py * stride;
            uint32_t *zrow = zb ? (zb + (size_t)py * w) : NULL;
            for (int px = minx; px <= maxx; px++) {
                int64_t w0 = (int64_t)(x2 - x1) * (py - y1) - (int64_t)(y2 - y1) * (px - x1);
                int64_t w1 = (int64_t)(x0 - x2) * (py - y2) - (int64_t)(y0 - y2) * (px - x2);
                int64_t w2 = (int64_t)(x1 - x0) * (py - y0) - (int64_t)(y1 - y0) * (px - x0);
                if (w0 < 0 || w1 < 0 || w2 < 0) continue;
                float l0 = (float)w0 * inv_a;
                float l1 = (float)w1 * inv_a;
                float l2 = (float)w2 * inv_a;
                uint32_t zz = (uint32_t)(l0 * fz0 + l1 * fz1 + l2 * fz2);
                if (zrow) {
                    if (zz >= zrow[px]) continue;
                    zrow[px] = zz;
                }
                int rr = (int)(l0 * r0 + l1 * r1 + l2 * r2 + 0.5f);
                int gg = (int)(l0 * g0 + l1 * g1 + l2 * g2 + 0.5f);
                int bb = (int)(l0 * b0 + l1 * b1 + l2 * b2 + 0.5f);
                if (rr > 255) rr = 255;
                if (gg > 255) gg = 255;
                if (bb > 255) bb = 255;
                frow[px] = ((uint32_t)rr << 16) | ((uint32_t)gg << 8) | (uint32_t)bb;
                written++;
            }
        }
    }
    hcr8_pix_out = written;
}

/* --- MMIO Handlers (Per-Core + Hardware Atomic SMP Spinlocks) --- */
static uint32_t mmio_read(VM *vm, Core *cpu, uint32_t addr) {
    if (addr >= MMIO_LOCK_BASE && addr < MMIO_LOCK_END) {
        uint32_t idx = (addr - MMIO_LOCK_BASE) >> 2;
        if (idx < MAX_HW_LOCKS) {
            if (__atomic_exchange_n(&vm->hw_locks[idx], 1u, __ATOMIC_ACQUIRE) == 0u) {
                vm->lock_owner[idx] = (int)cpu->id;
                return 1u;
            }
            return 0u;
        }
        return 0u;
    }
    switch (addr) {
        case MMIO_KEY_STATE: return vm->key_state;
        case MMIO_KEY_EVENT: {
            if (vm->key_head == vm->key_tail) return 0;
            uint32_t v = vm->key_fifo[vm->key_head];
            vm->key_head = (vm->key_head + 1) & 63;
            return v;
        }
        case MMIO_CHAR_IN: {
            if (vm->char_head == vm->char_tail) return 0;
            uint32_t v = vm->char_fifo[vm->char_head];
            vm->char_head = (vm->char_head + 1) & 255;
            return v;
        }
        case MMIO_MOUSE_X:   return (uint32_t)vm->mouse_x;
        case MMIO_MOUSE_Y:   return (uint32_t)vm->mouse_y;
        case MMIO_MOUSE_BTN: return vm->mouse_btn;
        case MMIO_TIMER_MS: {
            if (vm->headless) return vm->sim_timer_ms;
            LARGE_INTEGER now;
            QueryPerformanceCounter(&now);
            return (uint32_t)((now.QuadPart - vm->qpc_start.QuadPart) * 1000 / vm->qpc_freq.QuadPart);
        }
        case MMIO_FRAMES: return vm->frame_count;
        case MMIO_RAND: {
            uint32_t x = vm->prng;
            x ^= x << 13; x ^= x >> 17; x ^= x << 5;
            vm->prng = x;
            return x;
        }
        case MMIO_SER_IN:       return (uint32_t)ser_in_read(vm);
        case MMIO_DISK_SEC:     return vm->disk_sec;
        case MMIO_DISK_ADDR:    return vm->disk_addr;
        case MMIO_TRAP_VEC:     return cpu->trap_vec;
        case MMIO_EPC:          return cpu->epc;
        case MMIO_IRQ_VEC:      return cpu->irq_vec;
        case MMIO_IRQ_EN:       return cpu->irq_enable;
        case MMIO_IRQ_PERIOD:   return cpu->irq_period;
        case MMIO_IRQ_CAUSE:    return cpu->irq_cause;
        case MMIO_CYCLES_LO:    return (uint32_t)(cpu->cycles & 0xFFFFFFFFu);
        case MMIO_PREV_IRQ_EN:  return cpu->prev_irq_en;
        case MMIO_PTBR:         return cpu->ptbr;
        case MMIO_MMU_EN:       return cpu->mmu_en;
        case MMIO_NEXT_PRIV:    return cpu->next_priv;
        case MMIO_FAULT_VEC:    return cpu->fault_vec;
        case MMIO_FAULT_ADDR:   return cpu->fault_addr;
        case MMIO_CUR_PRIV:     return cpu->priv_mode;
        case MMIO_PREV_PRIV:    return cpu->prev_priv;
        case MMIO_XLAT_VA:      return cpu->xlat_res;
        case MMIO_CORE_ID:      return cpu->id;
        case MMIO_CPU1_ENTRY:   return vm->cpu1_entry;
        case MMIO_CPU1_SP:      return vm->cpu1_sp;
        case MMIO_CPU1_START:   return (uint32_t)vm->cores[1].active;
        case MMIO_CPU1_CYC:     return (uint32_t)(vm->cores[1].cycles & 0xFFFFFFFFu);
        case MMIO_CPU0_CYC:     return (uint32_t)(vm->cores[0].cycles & 0xFFFFFFFFu);
        case MMIO_PIPE_MODE:    return vm->pipe_mode;
        case MMIO_PIPE_IN_ADDR: return vm->pipe_in_addr;
        case MMIO_PIPE_IN_LEN:  return vm->pipe_in_len;
        case MMIO_PIPE_IN_POS:  return vm->pipe_in_pos;
        case MMIO_PIPE_OUT_ADR: return vm->pipe_out_addr;
        case MMIO_PIPE_OUT_CAP: return vm->pipe_out_cap;
        case MMIO_PIPE_OUT_LEN: return vm->pipe_out_len;
        case MMIO_NET_STATUS: {
            net_poll_rx(vm);
            uint32_t cnt = (uint32_t)((vm->net_rx_tail - vm->net_rx_head) & (NET_RX_SLOTS - 1));
            return 1u | (cnt ? 2u : 0u) | (cnt << 8);
        }
        case MMIO_NET_ADDR:     return vm->net_addr;
        case MMIO_NET_LEN:      return vm->net_len;
        case MMIO_NET_PORT:     return vm->net_port;
        case MMIO_NET_PEER:     return vm->net_peer;
        case MMIO_TCP_STATUS:   return tcp_poll_status(vm);
        case MMIO_TCP_ADDR:     return vm->tcp_addr;
        case MMIO_TCP_LEN:      return vm->tcp_len;
        case MMIO_TCP_PORT:     return vm->tcp_port;
        case MMIO_AUD_FREQ:     return vm->audio.freq[0];
        case MMIO_AUD_CTRL:     return vm->audio.ctrl[0];
        case MMIO_AUD1_FREQ:    return vm->audio.freq[1];
        case MMIO_AUD1_CTRL:    return vm->audio.ctrl[1];
        case MMIO_AUD2_FREQ:    return vm->audio.freq[2];
        case MMIO_AUD2_CTRL:    return vm->audio.ctrl[2];
        case MMIO_AUD3_FREQ:    return vm->audio.freq[3];
        case MMIO_AUD3_CTRL:    return vm->audio.ctrl[3];
        case MMIO_AUD_WAVE_IDX: return (uint32_t)vm->audio.scope[vm->audio.scope_idx & 63u];
        case MMIO_DISP_MODE:    return vm->disp_mode;
        case MMIO_DISP_W:       return vm->disp_w;
        case MMIO_DISP_H:       return vm->disp_h;
        case MMIO_RAM_MB:       return (uint32_t)(RAM_SIZE / (1024u * 1024u));
        case MMIO_BLIT_DST:     return cpu->blit_dst;
        case MMIO_BLIT_SRC:     return cpu->blit_src;
        case MMIO_BLIT_CNT:     return cpu->blit_cnt;
        case MMIO_TCPC_STATUS:  return tcpc_poll_status(vm);
        case MMIO_TCPC_ADDR:    return vm->tcpc_addr;
        case MMIO_TCPC_LEN:     return vm->tcpc_len;
        case MMIO_TCPC_PORT:    return vm->tcpc_port;
        case MMIO_TCPC_IP:      return vm->tcpc_ip;
        case MMIO_NUM_CORES:    return (uint32_t)MAX_CORES;
        case MMIO_SMP_SEL:      return vm->smp_sel;
        case MMIO_SMP_ENTRY:    return (vm->smp_sel < MAX_CORES) ? vm->ap_entry[vm->smp_sel] : 0u;
        case MMIO_SMP_SP:       return (vm->smp_sel < MAX_CORES) ? vm->ap_sp[vm->smp_sel] : 0u;
        case MMIO_SMP_START: {
            uint32_t mask = 0;
            for (int c = 0; c < MAX_CORES; c++) {
                if (vm->cores[c].active) mask |= (1u << c);
            }
            return mask;
        }
        case MMIO_CPU2_CYC:     return (uint32_t)(vm->cores[2].cycles & 0xFFFFFFFFu);
        case MMIO_CPU3_CYC:     return (uint32_t)(vm->cores[3].cycles & 0xFFFFFFFFu);
        case MMIO_CPU4_CYC:     return (uint32_t)(vm->cores[4].cycles & 0xFFFFFFFFu);
        case MMIO_CPU5_CYC:     return (uint32_t)(vm->cores[5].cycles & 0xFFFFFFFFu);
        case MMIO_CPU6_CYC:     return (uint32_t)(vm->cores[6].cycles & 0xFFFFFFFFu);
        case MMIO_CPU7_CYC:     return (uint32_t)(vm->cores[7].cycles & 0xFFFFFFFFu);
        case MMIO_DBG_BP:       return cpu->dbg_bp;
        case MMIO_DBG_STEP:     return cpu->dbg_step;
        case MMIO_BLIT_AUX:       return cpu->blit_aux;
        case MMIO_BOOT_DISP:
            if (vm->boot_disp_pref != 0u) return vm->boot_disp_pref;
            return vm->headless ? 1u : 2u;
        case MMIO_MOUSE_WHEEL: {
            int32_t w = vm->mouse_wheel;
            vm->mouse_wheel = 0;
            return (uint32_t)w;
        }
        case MMIO_CPU_CYC_VAL:
            return (vm->smp_sel < (uint32_t)MAX_CORES) ? (uint32_t)(vm->cores[vm->smp_sel].cycles & 0xFFFFFFFFu) : 0u;
        case MMIO_GPU_W:          return cpu->gpu_w;
        case MMIO_GPU_H:          return cpu->gpu_h;
        case MMIO_GPU_DST_STRIDE: return cpu->gpu_dst_stride;
        case MMIO_GPU_SRC_STRIDE: return cpu->gpu_src_stride;
        case MMIO_RTC_DATE: {
            time_t now = time(NULL);
            struct tm lt;
#ifdef _WIN32
            localtime_s(&lt, &now);
#else
            localtime_r(&now, &lt);
#endif
            return (((uint32_t)(lt.tm_year + 1900)) << 16)
                 | (((uint32_t)(lt.tm_mon + 1) & 0xFFu) << 8)
                 |  ((uint32_t)lt.tm_mday & 0xFFu);
        }
        case MMIO_RTC_TIME: {
            time_t now = time(NULL);
            struct tm lt;
#ifdef _WIN32
            localtime_s(&lt, &now);
#else
            localtime_r(&now, &lt);
#endif
            return (((uint32_t)lt.tm_wday & 7u) << 24)
                 | (((uint32_t)lt.tm_hour & 0xFFu) << 16)
                 | (((uint32_t)lt.tm_min  & 0xFFu) << 8)
                 |  ((uint32_t)lt.tm_sec  & 0xFFu);
        }
        case MMIO_RTC_EPOCH: return (uint32_t)time(NULL);
        case MMIO_DNS_HOST_ADDR:  return hcr2_dns_host_addr;
        case MMIO_DNS_STATUS: {
            int st = __atomic_load_n(&hcr2_dns_status, __ATOMIC_ACQUIRE);
            if (st == 1 && vm->headless) Sleep(1);
            return (uint32_t)st;
        }
        case MMIO_DNS_RESULT_IP:  return hcr2_dns_ip;
        case MMIO_HTTP_URL_ADDR:  return hcr2_http_url_addr;
        case MMIO_HTTP_BODY_ADDR: return hcr2_http_body_addr;
        case MMIO_HTTP_BODY_LEN:  return hcr2_http_body_len;
        case MMIO_HTTP_HDR_ADDR:  return hcr2_http_hdr_addr;
        case MMIO_HTTP_RESP_ADDR: return hcr2_http_resp_addr;
        case MMIO_HTTP_RESP_CAP:  return hcr2_http_resp_cap;
        case MMIO_HTTP_STATUS: {
            int st = __atomic_load_n(&hcr2_http_status, __ATOMIC_ACQUIRE);
            if (st == 1 && vm->headless) Sleep(1);
            return (uint32_t)st;
        }
        case MMIO_HTTP_CODE:      return hcr2_http_code;
        case MMIO_HTTP_RESP_LEN:  return hcr2_http_resp_len;
        case MMIO_DSP_CH_SEL:     return hcr4_dsp_sel;
        case MMIO_DSP_FREQ:       return hcr4_dsp_ch[hcr4_dsp_sel & 7u].freq;
        case MMIO_DSP_CTRL:       return hcr4_dsp_ch[hcr4_dsp_sel & 7u].ctrl;
        case MMIO_DSP_FM_MOD:     return hcr4_dsp_ch[hcr4_dsp_sel & 7u].fm_mod;
        case MMIO_DSP_FX:         return hcr4_dsp_fx;
        case MMIO_DSP_SPEC_IDX:   return hcr4_dsp_spec_idx;
        case MMIO_DSP_SPEC_VAL:   return hcr4_dsp_calc_band((int)(hcr4_dsp_spec_idx & 15u));
        case MMIO_DSP_CAPS:       return 0x53594D08u;
        case MMIO_HCLIP_ADDR:     return hcr4_clip_addr;
        case MMIO_HCLIP_CAP:      return hcr4_clip_cap;
        case MMIO_HCLIP_LEN:      return hcr4_clip_len;
        case MMIO_GFX2_FB_ADDR:   return hcr5_fb;
        case MMIO_GFX2_STRIDE:    return hcr5_stride;
        case MMIO_GFX2_X:         return hcr5_x;
        case MMIO_GFX2_Y:         return hcr5_y;
        case MMIO_GFX2_W:         return hcr5_w;
        case MMIO_GFX2_H:         return hcr5_h;
        case MMIO_GFX2_RADIUS:    return hcr5_radius;
        case MMIO_GFX2_COLOR:     return hcr5_color;
        case MMIO_GFX2_CAPS:      return vm->fpga_mode ? 0u : 0x47465832u;
        case MMIO_GLYPH_FB_ADDR:  return hcr6_fb;
        case MMIO_GLYPH_STRIDE:   return hcr6_stride;
        case MMIO_GLYPH_X:        return hcr6_x;
        case MMIO_GLYPH_Y:        return hcr6_y;
        case MMIO_GLYPH_SIZE:     return hcr6_size;
        case MMIO_GLYPH_COLOR:    return hcr6_color;
        case MMIO_GLYPH_STR_ADDR: return hcr6_str_addr;
        case MMIO_GLYPH_OUT_W:    return hcr6_out_w;
        case MMIO_GLYPH_CAPS:     return vm->fpga_mode ? 0u : 0x474C5950u;
        case MMIO_IMGDEC_SRC_ADDR: return hcr7_src_addr;
        case MMIO_IMGDEC_SRC_LEN:  return hcr7_src_len;
        case MMIO_IMGDEC_DST_ADDR: return hcr7_dst_addr;
        case MMIO_IMGDEC_MAX_W:    return hcr7_max_w;
        case MMIO_IMGDEC_MAX_H:    return hcr7_max_h;
        case MMIO_IMGDEC_OUT_W:    return hcr7_out_w;
        case MMIO_IMGDEC_OUT_H:    return hcr7_out_h;
        case MMIO_IMGDEC_STATUS:   return hcr7_status;
        case MMIO_IMGDEC_CAPS:     return vm->fpga_mode ? 0u : 0x494D4731u;
        case MMIO_GPU3D_FB:        return hcr8_fb;
        case MMIO_GPU3D_ZBUF:      return hcr8_zbuf;
        case MMIO_GPU3D_W:         return hcr8_w;
        case MMIO_GPU3D_H:         return hcr8_h;
        case MMIO_GPU3D_STRIDE:    return hcr8_stride;
        case MMIO_GPU3D_CLEAR_COL: return hcr8_clear_col;
        case MMIO_GPU3D_VBUF:      return hcr8_vbuf;
        case MMIO_GPU3D_TRI_CNT:   return hcr8_tri_cnt;
        case MMIO_GPU3D_PIX_OUT:   return hcr8_pix_out;
        case MMIO_GPU3D_CAPS:      return vm->fpga_mode ? 0u : 0x54495433u;
        default: return 0;
    }
}

static void mmio_write(VM *vm, Core *cpu, uint32_t addr, uint32_t val) {
    if (addr >= MMIO_LOCK_BASE && addr < MMIO_LOCK_END) {
        uint32_t idx = (addr - MMIO_LOCK_BASE) >> 2;
        if (idx < MAX_HW_LOCKS) {
            if (!val) vm->lock_owner[idx] = -1;
            __atomic_store_n(&vm->hw_locks[idx], val ? 1u : 0u, __ATOMIC_RELEASE);
        }
        return;
    }
    switch (addr) {
        case MMIO_VSYNC:
            vm->frame_count++;
            if (vm->headless) {
                uint8_t aud_tmp[AUD_SAMPLES];
                audio_mix_frame(&vm->audio, aud_tmp);
                vm->sim_timer_ms += 16;
                if (!vm->use_mt) {
                    /* BLIT2D cuts Core 0 frame cycles ~15x; keep deterministic ST AP frame budget (~200k cyc/frame) */
                    uint64_t c0_delta = (cpu->cycles >= vm->c0_last_vsync_cyc) ? (cpu->cycles - vm->c0_last_vsync_cyc) : 0;
                    vm->c0_last_vsync_cyc = cpu->cycles;
                    /* Big-kernel-lock catch-up: if an AP core holds LOCK0 (e.g. in-OS zsc3+zld SYS_BUILD),
                     * let it finish its critical section before the frame advances (v13 frame semantics). */
                    if (vm->hw_locks[0] && vm->lock_owner[0] >= 1 && vm->lock_owner[0] < MAX_CORES) {
                        Core *own = &vm->cores[vm->lock_owner[0]];
                        uint64_t spent = 0;
                        while (vm->hw_locks[0] && own->active && !vm->halted && spent < 200000000ull) {
                            uint64_t before = own->cycles;
                            step_core(vm, own, 8192);
                            if (own->cycles == before) break;
                            spent += own->cycles - before;
                        }
                    }
                    (void)c0_delta;
                }
                if (vm->pace_ms > 0) Sleep(vm->pace_ms);
                update_headless_inputs(vm);
                if (vm->max_frames > 0 && vm->frame_count >= vm->max_frames) {
                    vm->halted = 1;
                }
            } else {
                gui_present_and_sync(vm);
            }
            break;
        case MMIO_SER_OUT:
            if (vm->pipe_mode & 2u) {
                if (vm->pipe_out_len < vm->pipe_out_cap) {
                    uint32_t dst = vm->pipe_out_addr + vm->pipe_out_len;
                    if (dst < RAM_SIZE) {
                        vm->ram[dst] = (uint8_t)(val & 0xFF);
                        vm->pipe_out_len++;
                    }
                }
            } else if (vm->ser_out) {
                fputc((int)(val & 0xFF), vm->ser_out);
            }
            break;
        case MMIO_DBG_OUT:
            fputc((int)(val & 0xFF), stderr);
            if ((val & 0xFF) == '\n') fflush(stderr);
            break;
        case MMIO_DISK_SEC:  vm->disk_sec = val; break;
        case MMIO_DISK_ADDR: vm->disk_addr = val; break;
        case MMIO_DISK_CMD:
            if (vm->disk_sec < DISK_SECTORS &&
                (vm->disk_addr + SECTOR_SIZE <= VRAM_BASE ||
                 (vm->disk_addr >= MMIO_END && vm->disk_addr + SECTOR_SIZE <= RAM_SIZE))) {
                if (val == 1) {
                    memcpy(vm->ram + vm->disk_addr, vm->disk + (uint64_t)vm->disk_sec * SECTOR_SIZE, SECTOR_SIZE);
                    __atomic_add_fetch(&vm->jit_global_gen, 1u, __ATOMIC_RELEASE);
                } else if (val == 2) {
                    memcpy(vm->disk + (uint64_t)vm->disk_sec * SECTOR_SIZE, vm->ram + vm->disk_addr, SECTOR_SIZE);
                    vm->disk_dirty = 1;
                }
            }
            break;
        case MMIO_AUD_FREQ:     vm->audio.freq[0] = val; break;
        case MMIO_AUD_CTRL:     vm->audio.ctrl[0] = val; break;
        case MMIO_AUD1_FREQ:    vm->audio.freq[1] = val; break;
        case MMIO_AUD1_CTRL:    vm->audio.ctrl[1] = val; break;
        case MMIO_AUD2_FREQ:    vm->audio.freq[2] = val; break;
        case MMIO_AUD2_CTRL:    vm->audio.ctrl[2] = val; break;
        case MMIO_AUD3_FREQ:    vm->audio.freq[3] = val; break;
        case MMIO_AUD3_CTRL:    vm->audio.ctrl[3] = val; break;
        case MMIO_AUD_WAVE_IDX: vm->audio.scope_idx = val & 63u; break;
        case MMIO_DISP_MODE:
            if (val == 2u) {
                vm->disp_mode = 2u;
                vm->disp_w    = VRAM_HD_W;
                vm->disp_h    = VRAM_HD_H;
                vm->disp_vram = VRAM_HD_BASE;
            } else if (val == 1u) {
                vm->disp_mode = 1u;
                vm->disp_w    = VRAM_HI_W;
                vm->disp_h    = VRAM_HI_H;
                vm->disp_vram = VRAM_HI_BASE;
            } else {
                vm->disp_mode = 0u;
                vm->disp_w    = VRAM_W;
                vm->disp_h    = VRAM_H;
                vm->disp_vram = VRAM_BASE;
            }
            if (!vm->headless) gui_apply_mode_size(vm);
            break;
        case MMIO_BLIT_DST:       cpu->blit_dst = val; break;
        case MMIO_BLIT_SRC:       cpu->blit_src = val; break;
        case MMIO_BLIT_CNT:       cpu->blit_cnt = val; break;
        case MMIO_BLIT_AUX:       cpu->blit_aux = val; break;
        case MMIO_GPU_W:          cpu->gpu_w = val; break;
        case MMIO_GPU_H:          cpu->gpu_h = val; break;
        case MMIO_GPU_DST_STRIDE: cpu->gpu_dst_stride = val; break;
        case MMIO_GPU_SRC_STRIDE: cpu->gpu_src_stride = val; break;
        case MMIO_DNS_HOST_ADDR:  hcr2_dns_host_addr = val; break;
        case MMIO_DNS_CMD:
            if (val == 0u) {
                __atomic_store_n(&hcr2_dns_status, 0, __ATOMIC_RELEASE);
                hcr2_dns_ip = 0;
            } else if (val == 1u && __atomic_load_n(&hcr2_dns_status, __ATOMIC_ACQUIRE) != 1) {
                hcr2_dns_ip = 0;
                __atomic_store_n(&hcr2_dns_status, 1, __ATOMIC_RELEASE);
                HANDLE th = CreateThread(NULL, 0, hcr2_dns_worker, vm, 0, NULL);
                if (th) CloseHandle(th);
                else __atomic_store_n(&hcr2_dns_status, 3, __ATOMIC_RELEASE);
            }
            break;
        case MMIO_HTTP_URL_ADDR:  hcr2_http_url_addr  = val; break;
        case MMIO_HTTP_BODY_ADDR: hcr2_http_body_addr = val; break;
        case MMIO_HTTP_BODY_LEN:  hcr2_http_body_len  = val; break;
        case MMIO_HTTP_HDR_ADDR:  hcr2_http_hdr_addr  = val; break;
        case MMIO_HTTP_RESP_ADDR: hcr2_http_resp_addr = val; break;
        case MMIO_HTTP_RESP_CAP:  hcr2_http_resp_cap  = val; break;
        case MMIO_HTTP_CMD:
            if (val == 0u) {
                __atomic_store_n(&hcr2_http_status, 0, __ATOMIC_RELEASE);
                hcr2_http_code = 0; hcr2_http_resp_len = 0;
            } else if ((val == 1u || val == 2u) && __atomic_load_n(&hcr2_http_status, __ATOMIC_ACQUIRE) != 1) {
                hcr2_http_is_post = (val == 2u) ? 1 : 0;
                hcr2_http_code = 0; hcr2_http_resp_len = 0;
                __atomic_store_n(&hcr2_http_status, 1, __ATOMIC_RELEASE);
                HANDLE th = CreateThread(NULL, 0, hcr2_http_worker, vm, 0, NULL);
                if (th) CloseHandle(th);
                else __atomic_store_n(&hcr2_http_status, 3, __ATOMIC_RELEASE);
            }
            break;
        case MMIO_DSP_CH_SEL:   hcr4_dsp_sel = val & 7u; break;
        case MMIO_DSP_FREQ:
            hcr4_dsp_ch[hcr4_dsp_sel & 7u].freq = val;
            if ((hcr4_dsp_sel & 7u) < 4u) vm->audio.freq[hcr4_dsp_sel & 3u] = val;
            break;
        case MMIO_DSP_CTRL:
            hcr4_dsp_ch[hcr4_dsp_sel & 7u].ctrl = val;
            if ((hcr4_dsp_sel & 7u) < 4u) {
                uint32_t gate = val & 1u;
                uint32_t wave = (val >> 1) & 3u;
                uint32_t vol  = (val >> 8) & 0xFFu;
                vm->audio.ctrl[hcr4_dsp_sel & 3u] = gate ? ((wave << 8) | vol) : 0u;
            }
            break;
        case MMIO_DSP_FM_MOD:   hcr4_dsp_ch[hcr4_dsp_sel & 7u].fm_mod = val; break;
        case MMIO_DSP_FX:       hcr4_dsp_fx = val; break;
        case MMIO_DSP_SPEC_IDX: hcr4_dsp_spec_idx = val & 15u; break;
        case MMIO_HCLIP_ADDR:   hcr4_clip_addr = val; break;
        case MMIO_HCLIP_CAP:    hcr4_clip_cap  = val; break;
        case MMIO_HCLIP_CMD:
            if (val == 2u) {
                /* Guest -> Host clipboard write */
                uint32_t n = hcr4_clip_cap;
                if (n > 4095u) n = 4095u;
                if (hcr4_clip_addr < RAM_SIZE && (uint64_t)hcr4_clip_addr + n <= RAM_SIZE) {
                    memcpy(hcr4_clip_shadow, vm->ram + hcr4_clip_addr, n);
                    hcr4_clip_shadow[n] = 0;
                    hcr4_clip_shadow_len = n;
                    hcr4_clip_len = n;
                    if (!vm->headless && OpenClipboard(NULL)) {
                        EmptyClipboard();
                        HGLOBAL hg = GlobalAlloc(GMEM_MOVEABLE, n + 1);
                        if (hg) {
                            char *p = (char *)GlobalLock(hg);
                            if (p) { memcpy(p, hcr4_clip_shadow, n + 1); GlobalUnlock(hg); }
                            SetClipboardData(CF_TEXT, hg);
                        }
                        CloseClipboard();
                    }
                } else { hcr4_clip_len = 0; }
            } else if (val == 1u) {
                /* Host -> Guest clipboard read */
                const char *src = hcr4_clip_shadow;
                uint32_t slen = hcr4_clip_shadow_len;
                char win_tmp[4096];
                if (!vm->headless && OpenClipboard(NULL)) {
                    HANDLE hData = GetClipboardData(CF_TEXT);
                    if (hData) {
                        const char *p = (const char *)GlobalLock(hData);
                        if (p) {
                            size_t l = strlen(p); if (l > 4095) l = 4095;
                            memcpy(win_tmp, p, l); win_tmp[l] = 0;
                            src = win_tmp; slen = (uint32_t)l;
                            GlobalUnlock(hData);
                        }
                    }
                    CloseClipboard();
                }
                uint32_t cap = hcr4_clip_cap;
                if (cap > 4096u) cap = 4096u;
                if (hcr4_clip_addr < RAM_SIZE && cap > 0) {
                    if ((uint64_t)hcr4_clip_addr + cap > RAM_SIZE) cap = (uint32_t)(RAM_SIZE - hcr4_clip_addr);
                    uint32_t cp = (slen < cap - 1u) ? slen : (cap - 1u);
                    memcpy(vm->ram + hcr4_clip_addr, src, cp);
                    vm->ram[hcr4_clip_addr + cp] = 0;
                    hcr4_clip_len = cp;
                } else { hcr4_clip_len = 0; }
            }
            break;
        case MMIO_GFX2_FB_ADDR: hcr5_fb = val; break;
        case MMIO_GFX2_STRIDE:  hcr5_stride = val; break;
        case MMIO_GFX2_X:       hcr5_x = val; break;
        case MMIO_GFX2_Y:       hcr5_y = val; break;
        case MMIO_GFX2_W:       hcr5_w = val; break;
        case MMIO_GFX2_H:       hcr5_h = val; break;
        case MMIO_GFX2_RADIUS:  hcr5_radius = val; break;
        case MMIO_GFX2_COLOR:   hcr5_color = val; break;
        case MMIO_GFX2_CMD:     hcr5_exec_gfx2(vm, val); break;
        case MMIO_GLYPH_FB_ADDR:  hcr6_fb = val; break;
        case MMIO_GLYPH_STRIDE:   hcr6_stride = val; break;
        case MMIO_GLYPH_X:        hcr6_x = val; break;
        case MMIO_GLYPH_Y:        hcr6_y = val; break;
        case MMIO_GLYPH_SIZE:     hcr6_size = val; break;
        case MMIO_GLYPH_COLOR:    hcr6_color = val; break;
        case MMIO_GLYPH_STR_ADDR: hcr6_str_addr = val; break;
        case MMIO_GLYPH_CMD:      hcr6_exec_glyph(vm, val); break;
        case MMIO_IMGDEC_SRC_ADDR: hcr7_src_addr = val; break;
        case MMIO_IMGDEC_SRC_LEN:  hcr7_src_len  = val; break;
        case MMIO_IMGDEC_DST_ADDR: hcr7_dst_addr = val; break;
        case MMIO_IMGDEC_MAX_W:    hcr7_max_w    = val; break;
        case MMIO_IMGDEC_MAX_H:    hcr7_max_h    = val; break;
        case MMIO_IMGDEC_CMD:      hcr7_exec_imgdec(vm, val); break;
        case MMIO_GPU3D_FB:        hcr8_fb        = val; break;
        case MMIO_GPU3D_ZBUF:      hcr8_zbuf      = val; break;
        case MMIO_GPU3D_W:         hcr8_w         = val; break;
        case MMIO_GPU3D_H:         hcr8_h         = val; break;
        case MMIO_GPU3D_STRIDE:    hcr8_stride    = val; break;
        case MMIO_GPU3D_CLEAR_COL: hcr8_clear_col = val; break;
        case MMIO_GPU3D_VBUF:      hcr8_vbuf      = val; break;
        case MMIO_GPU3D_TRI_CNT:   hcr8_tri_cnt   = val; break;
        case MMIO_GPU3D_CMD:       hcr8_exec_gpu3d(vm, val); break;
        case MMIO_CORE_IDLE:
            cpu->idle_hint = 1;
            break;
        case MMIO_BLIT_CMD: {
            if (val >= 5u && val <= 10u) {
                /* ZS-32 v14.0 Hardware 2D GPU Rectangle Engine (Per-Core Lock-Free 1-shot 2D DMA!) */
                uint32_t gw = cpu->gpu_w, gh = cpu->gpu_h;
                uint32_t ds = cpu->gpu_dst_stride, ss = cpu->gpu_src_stride;
                if (gw > 0 && gh > 0 && ds >= gw &&
                    (uint64_t)cpu->blit_dst + ((uint64_t)(gh - 1u) * ds + gw) * 4u <= RAM_SIZE) {
                    uint32_t *dst0 = (uint32_t *)(vm->ram + cpu->blit_dst);
                    if (val == 5u) {
                        uint32_t col = cpu->blit_src;
                        for (uint32_t y = 0; y < gh; y++) {
                            uint32_t *row = dst0 + (uint64_t)y * ds;
                            for (uint32_t x = 0; x < gw; x++) row[x] = col;
                        }
                    } else if (val == 6u) {
                        uint32_t src = cpu->blit_src;
                        uint32_t a   = (src >> 24) & 0xFFu;
                        uint32_t inv = 256u - a;
                        uint32_t sr  = ((src >> 16) & 0xFFu) * a;
                        uint32_t sg  = ((src >>  8) & 0xFFu) * a;
                        uint32_t sb  = ( src        & 0xFFu) * a;
                        for (uint32_t y = 0; y < gh; y++) {
                            uint32_t *row = dst0 + (uint64_t)y * ds;
                            for (uint32_t x = 0; x < gw; x++) {
                                uint32_t d = row[x];
                                uint32_t r = (sr + ((d >> 16) & 0xFFu) * inv) >> 8;
                                uint32_t g = (sg + ((d >>  8) & 0xFFu) * inv) >> 8;
                                uint32_t b = (sb + ( d        & 0xFFu) * inv) >> 8;
                                row[x] = (r << 16) | (g << 8) | b;
                            }
                        }
                    } else if (val == 7u) {
                        if (ss >= gw && (uint64_t)cpu->blit_src + ((uint64_t)(gh - 1u) * ss + gw) * 4u <= RAM_SIZE) {
                            const uint32_t *src0 = (const uint32_t *)(vm->ram + cpu->blit_src);
                            size_t row_bytes = (size_t)gw * 4u;
                            for (uint32_t y = 0; y < gh; y++) {
                                memcpy(dst0 + (uint64_t)y * ds, src0 + (uint64_t)y * ss, row_bytes);
                            }
                        }
                    } else if (val == 8u) {
                        uint32_t c0 = cpu->blit_src, c1 = cpu->blit_aux;
                        int32_t r0 = (int32_t)((c0 >> 16) & 0xFFu), g0 = (int32_t)((c0 >> 8) & 0xFFu), b0 = (int32_t)(c0 & 0xFFu);
                        int32_t dr = (int32_t)((c1 >> 16) & 0xFFu) - r0;
                        int32_t dg = (int32_t)((c1 >>  8) & 0xFFu) - g0;
                        int32_t db = (int32_t)( c1        & 0xFFu) - b0;
                        uint32_t den = (gh > 1u) ? (gh - 1u) : 1u;
                        for (uint32_t y = 0; y < gh; y++) {
                            uint32_t r = (uint32_t)(r0 + (dr * (int32_t)y) / (int32_t)den);
                            uint32_t g = (uint32_t)(g0 + (dg * (int32_t)y) / (int32_t)den);
                            uint32_t b = (uint32_t)(b0 + (db * (int32_t)y) / (int32_t)den);
                            uint32_t col = (r << 16) | (g << 8) | b;
                            uint32_t *row = dst0 + (uint64_t)y * ds;
                            for (uint32_t x = 0; x < gw; x++) row[x] = col;
                        }
                    } else if (val == 9u) {
                        uint32_t c0 = cpu->blit_src, c1 = cpu->blit_aux;
                        int32_t r0 = (int32_t)((c0 >> 16) & 0xFFu), g0 = (int32_t)((c0 >> 8) & 0xFFu), b0 = (int32_t)(c0 & 0xFFu);
                        int32_t dr = (int32_t)((c1 >> 16) & 0xFFu) - r0;
                        int32_t dg = (int32_t)((c1 >>  8) & 0xFFu) - g0;
                        int32_t db = (int32_t)( c1        & 0xFFu) - b0;
                        uint32_t den = (gw > 1u) ? (gw - 1u) : 1u;
                        for (uint32_t x = 0; x < gw; x++) {
                            uint32_t r = (uint32_t)(r0 + (dr * (int32_t)x) / (int32_t)den);
                            uint32_t g = (uint32_t)(g0 + (dg * (int32_t)x) / (int32_t)den);
                            uint32_t b = (uint32_t)(b0 + (db * (int32_t)x) / (int32_t)den);
                            dst0[x] = (r << 16) | (g << 8) | b;
                        }
                        size_t row_bytes = (size_t)gw * 4u;
                        for (uint32_t y = 1; y < gh; y++) {
                            memcpy(dst0 + (uint64_t)y * ds, dst0, row_bytes);
                        }
                    } else if (val == 10u) {
                        uint32_t col = cpu->blit_src;
                        uint32_t sp  = (cpu->blit_aux >= 4u) ? cpu->blit_aux : 48u;
                        for (uint32_t y = 40; y < gh; y += sp) {
                            uint32_t *row = dst0 + (uint64_t)y * ds;
                            for (uint32_t x = 0; x < gw; x++) row[x] = col;
                        }
                        for (uint32_t x = 40; x < gw; x += sp) {
                            for (uint32_t y = 0; y < gh; y++) dst0[(uint64_t)y * ds + x] = col;
                        }
                    }
                }
                break;
            }
            uint64_t bytes = (uint64_t)cpu->blit_cnt * 4u;
            if (bytes > 0 && (uint64_t)cpu->blit_dst + bytes <= RAM_SIZE) {
                if (val == 1u) {
                    uint32_t *dp = (uint32_t *)(vm->ram + cpu->blit_dst);
                    uint32_t col = cpu->blit_src;
                    for (uint32_t i = 0; i < cpu->blit_cnt; i++) dp[i] = col;
                } else if (val == 2u && (uint64_t)cpu->blit_src + bytes <= RAM_SIZE) {
                    memmove(vm->ram + cpu->blit_dst, vm->ram + cpu->blit_src, (size_t)bytes);
                    uint32_t p0 = cpu->blit_dst >> 12, p1 = (uint32_t)((cpu->blit_dst + bytes - 1u) >> 12);
                    for (uint32_t p = p0; p <= p1; p++) {
                        if (vm->jit_exec_page[p]) {
                            vm->jit_exec_page[p] = 0;
                            __atomic_add_fetch(&vm->jit_global_gen, 1u, __ATOMIC_RELEASE);
                            break;
                        }
                    }
                } else if (val == 3u) {
                    uint32_t *dp = (uint32_t *)(vm->ram + cpu->blit_dst);
                    uint32_t src = cpu->blit_src;
                    uint32_t a   = (src >> 24) & 0xFFu;
                    uint32_t inv = 256u - a;
                    uint32_t sr  = ((src >> 16) & 0xFFu) * a;
                    uint32_t sg  = ((src >>  8) & 0xFFu) * a;
                    uint32_t sb  = ( src        & 0xFFu) * a;
                    for (uint32_t i = 0; i < cpu->blit_cnt; i++) {
                        uint32_t d = dp[i];
                        uint32_t r = (sr + ((d >> 16) & 0xFFu) * inv) >> 8;
                        uint32_t g = (sg + ((d >>  8) & 0xFFu) * inv) >> 8;
                        uint32_t b = (sb + ( d        & 0xFFu) * inv) >> 8;
                        dp[i] = (r << 16) | (g << 8) | b;
                    }
                } else if (val == 4u) {
                    uint32_t *dp = (uint32_t *)(vm->ram + cpu->blit_dst);
                    uint32_t c0  = cpu->blit_src;
                    uint32_t c1  = cpu->blit_aux;
                    int32_t r0 = (int32_t)((c0 >> 16) & 0xFFu), g0 = (int32_t)((c0 >> 8) & 0xFFu), b0 = (int32_t)(c0 & 0xFFu);
                    int32_t dr = (int32_t)((c1 >> 16) & 0xFFu) - r0;
                    int32_t dg = (int32_t)((c1 >>  8) & 0xFFu) - g0;
                    int32_t db = (int32_t)( c1        & 0xFFu) - b0;
                    uint32_t den = (cpu->blit_cnt > 1u) ? (cpu->blit_cnt - 1u) : 1u;
                    for (uint32_t i = 0; i < cpu->blit_cnt; i++) {
                        uint32_t r = (uint32_t)(r0 + (dr * (int32_t)i) / (int32_t)den);
                        uint32_t g = (uint32_t)(g0 + (dg * (int32_t)i) / (int32_t)den);
                        uint32_t b = (uint32_t)(b0 + (db * (int32_t)i) / (int32_t)den);
                        dp[i] = (r << 16) | (g << 8) | b;
                    }
                }
            }
            break;
        }
        case MMIO_TRAP_VEC:     cpu->trap_vec = val; break;
        case MMIO_EPC:          cpu->epc = val; break;
        case MMIO_IRQ_VEC:      cpu->irq_vec = val; break;
        case MMIO_IRQ_EN:       cpu->irq_enable = val ? 1u : 0u; break;
        case MMIO_IRQ_PERIOD:   cpu->irq_period = val; cpu->irq_counter = 0; break;
        case MMIO_PTBR:         cpu->ptbr = val & 0xFFFFF000u; core_flush_tlb(vm, cpu); break;
        case MMIO_MMU_EN:       cpu->mmu_en = val ? 1u : 0u; core_flush_tlb(vm, cpu); break;
        case MMIO_NEXT_PRIV:    cpu->next_priv = val ? PRIV_USER : PRIV_KERN; break;
        case MMIO_FAULT_VEC:    cpu->fault_vec = val; break;
        case MMIO_XLAT_VA: {
            if (val < USER_VA_LIMIT && cpu->ptbr + 4096u <= RAM_SIZE) {
                uint32_t pte = read_u32_le(vm->ram + cpu->ptbr + ((val >> 12) << 2));
                if ((pte & PTE_V) && (pte & PTE_U)) {
                    uint32_t pa = (pte & 0xFFFFF000u) | (val & 0xFFFu);
                    cpu->xlat_res = (pa < RAM_SIZE) ? pa : 0xFFFFFFFFu;
                } else {
                    cpu->xlat_res = 0xFFFFFFFFu;
                }
            } else {
                cpu->xlat_res = 0xFFFFFFFFu;
            }
            break;
        }
        case MMIO_CPU1_ENTRY:   vm->cpu1_entry = val; vm->ap_entry[1] = val; break;
        case MMIO_CPU1_SP:      vm->cpu1_sp = val; vm->ap_sp[1] = val; break;
        case MMIO_CPU1_START:
            if (val == 1u) {
                /* Cold-boot Core 1 at cpu1_entry / cpu1_sp */
                Core *c1 = &vm->cores[1];
                __atomic_store_n(&c1->active, 0, __ATOMIC_RELEASE);
                memset(c1->r, 0, sizeof(c1->r));
                c1->trap_vec = 0; c1->epc = 0; c1->irq_vec = 0; c1->irq_enable = 0;
                c1->prev_irq_en = 0; c1->irq_period = 0; c1->irq_counter = 0; c1->irq_cause = 0;
                c1->ptbr = 0; c1->mmu_en = 0; c1->next_priv = 0; c1->prev_priv = 0;
                c1->fault_vec = 0; c1->fault_addr = 0; c1->dbg_bp = 0; c1->dbg_step = 0;
                c1->idle_hint = 0; c1->trapped_inst = 0;
                c1->id = 1;
                c1->pc = vm->cpu1_entry;
                c1->r[14] = vm->cpu1_sp;
                c1->priv_mode = PRIV_KERN;
                core_flush_tlb(vm, c1);
                __atomic_store_n(&c1->active, 1, __ATOMIC_RELEASE);
                ensure_ap_thread(vm, 1);
            } else if (val == 2u) {
                /* Resume Core 1 in place */
                __atomic_store_n(&vm->cores[1].active, 1, __ATOMIC_RELEASE);
                ensure_ap_thread(vm, 1);
            } else {
                /* Pause Core 1 cleanly in place */
                __atomic_store_n(&vm->cores[1].active, 0, __ATOMIC_RELEASE);
            }
            break;
        case MMIO_SMP_SEL:
            if (val < (uint32_t)MAX_CORES) vm->smp_sel = val;
            break;
        case MMIO_SMP_ENTRY:
            if (vm->smp_sel >= 1u && vm->smp_sel < (uint32_t)MAX_CORES) {
                vm->ap_entry[vm->smp_sel] = val;
                if (vm->smp_sel == 1u) vm->cpu1_entry = val;
            }
            break;
        case MMIO_SMP_SP:
            if (vm->smp_sel >= 1u && vm->smp_sel < (uint32_t)MAX_CORES) {
                vm->ap_sp[vm->smp_sel] = val;
                if (vm->smp_sel == 1u) vm->cpu1_sp = val;
            }
            break;
        case MMIO_SMP_START:
            if (vm->smp_sel >= 1u && vm->smp_sel < (uint32_t)MAX_CORES) {
                Core *ap = &vm->cores[vm->smp_sel];
                if (val == 1u) {
                    __atomic_store_n(&ap->active, 0, __ATOMIC_RELEASE);
                    memset(ap->r, 0, sizeof(ap->r));
                    ap->trap_vec = 0; ap->epc = 0; ap->irq_vec = 0; ap->irq_enable = 0;
                    ap->prev_irq_en = 0; ap->irq_period = 0; ap->irq_counter = 0; ap->irq_cause = 0;
                    ap->ptbr = 0; ap->mmu_en = 0; ap->next_priv = 0; ap->prev_priv = 0;
                    ap->fault_vec = 0; ap->fault_addr = 0; ap->dbg_bp = 0; ap->dbg_step = 0;
                    ap->idle_hint = 0; ap->trapped_inst = 0;
                    ap->id = vm->smp_sel;
                    ap->pc = vm->ap_entry[vm->smp_sel];
                    ap->r[14] = vm->ap_sp[vm->smp_sel];
                    ap->priv_mode = PRIV_KERN;
                    core_flush_tlb(vm, ap);
                    __atomic_store_n(&ap->active, 1, __ATOMIC_RELEASE);
                    ensure_ap_thread(vm, (int)vm->smp_sel);
                } else if (val == 2u) {
                    __atomic_store_n(&ap->active, 1, __ATOMIC_RELEASE);
                    ensure_ap_thread(vm, (int)vm->smp_sel);
                } else {
                    __atomic_store_n(&ap->active, 0, __ATOMIC_RELEASE);
                }
            }
            break;
        case MMIO_PIPE_MODE:    vm->pipe_mode = val; break;
        case MMIO_PIPE_IN_ADDR: vm->pipe_in_addr = val; break;
        case MMIO_PIPE_IN_LEN:  vm->pipe_in_len = val; break;
        case MMIO_PIPE_IN_POS:  vm->pipe_in_pos = val; break;
        case MMIO_PIPE_OUT_ADR: vm->pipe_out_addr = val; break;
        case MMIO_PIPE_OUT_CAP: vm->pipe_out_cap = val; break;
        case MMIO_PIPE_OUT_LEN: vm->pipe_out_len = val; break;
        case MMIO_NET_ADDR:     vm->net_addr = val; break;
        case MMIO_NET_LEN:      vm->net_len = val; break;
        case MMIO_NET_PEER:     vm->net_peer = val; break;
        case MMIO_NET_CMD:
            if (val == 1u) {
                /* TX packet from DMA RAM */
                if (vm->net_len > 0 && vm->net_len <= NET_MAX_PKT &&
                    vm->net_addr + vm->net_len <= RAM_SIZE) {
                    net_tx(vm, vm->ram + vm->net_addr, vm->net_len);
                }
            } else if (val == 2u) {
                /* RX dequeue next packet into DMA RAM */
                net_poll_rx(vm);
                if (vm->net_rx_head != vm->net_rx_tail) {
                    uint32_t plen = vm->net_rx_len[vm->net_rx_head];
                    if (vm->net_addr + plen <= RAM_SIZE) {
                        memcpy(vm->ram + vm->net_addr, vm->net_rx_q[vm->net_rx_head], plen);
                    }
                    vm->net_len = plen;
                    vm->net_rx_head = (vm->net_rx_head + 1) & (NET_RX_SLOTS - 1);
                } else {
                    vm->net_len = 0;
                }
            }
            break;
        case MMIO_TCP_ADDR:     vm->tcp_addr = val; break;
        case MMIO_TCP_LEN:      vm->tcp_len = val; break;
        case MMIO_TCP_PORT:     if (vm->tcp_listen_sock == INVALID_SOCKET) vm->tcp_port = val; break;
        case MMIO_TCP_CMD:
            if (val == 1u) {
                tcp_do_listen(vm);
            } else if (val == 2u) {
                (void)tcp_poll_status(vm);
            } else if (val == 3u) {
                /* Non-blocking TCP RECV into DMA RAM */
                if (vm->tcp_client_sock == INVALID_SOCKET || vm->tcp_addr >= RAM_SIZE) {
                    vm->tcp_len = 0xFFFFFFFFu;
                } else {
                    uint32_t cap = vm->tcp_len;
                    if (cap > TCP_MAX_BUF) cap = TCP_MAX_BUF;
                    if (vm->tcp_addr + cap > RAM_SIZE) cap = RAM_SIZE - vm->tcp_addr;
                    int n = recv(vm->tcp_client_sock, (char *)(vm->ram + vm->tcp_addr), (int)cap, 0);
                    if (n > 0) {
                        vm->tcp_len = (uint32_t)n;
                    } else if (n == 0) {
                        tcp_close_client(vm);
                        vm->tcp_len = 0xFFFFFFFFu;
                    } else {
                        int err = WSAGetLastError();
                        if (err == WSAEWOULDBLOCK) vm->tcp_len = 0;
                        else { tcp_close_client(vm); vm->tcp_len = 0xFFFFFFFFu; }
                    }
                }
            } else if (val == 4u) {
                /* TCP SEND from DMA RAM */
                if (vm->tcp_client_sock != INVALID_SOCKET && vm->tcp_len > 0 &&
                    vm->tcp_len <= TCP_MAX_BUF && vm->tcp_addr + vm->tcp_len <= RAM_SIZE) {
                    uint32_t sent = 0;
                    int tries = 0;
                    while (sent < vm->tcp_len && tries < 40) {
                        int n = send(vm->tcp_client_sock,
                                     (const char *)(vm->ram + vm->tcp_addr + sent),
                                     (int)(vm->tcp_len - sent), 0);
                        if (n > 0) { sent += (uint32_t)n; }
                        else if (WSAGetLastError() == WSAEWOULDBLOCK) { Sleep(2); tries++; }
                        else { tcp_close_client(vm); break; }
                    }
                    vm->tcp_len = sent;
                } else {
                    vm->tcp_len = 0;
                }
            } else if (val == 5u) {
                tcp_close_client(vm);
            }
            break;
        case MMIO_TCPC_ADDR: vm->tcpc_addr = val; break;
        case MMIO_TCPC_LEN:  vm->tcpc_len  = val; break;
        case MMIO_TCPC_PORT: vm->tcpc_port = val & 0xFFFFu; break;
        case MMIO_TCPC_IP:   vm->tcpc_ip   = val; break;
        case MMIO_TCPC_CMD:
            if (val == 1u) {
                tcpc_connect(vm);
            } else if (val == 2u) {
                /* Outbound TCP SEND */
                if (vm->tcpc_sock != INVALID_SOCKET && vm->tcpc_len > 0 &&
                    vm->tcpc_len <= TCP_MAX_BUF && vm->tcpc_addr + vm->tcpc_len <= RAM_SIZE) {
                    uint32_t sent = 0;
                    int tries = 0;
                    while (sent < vm->tcpc_len && tries < 40) {
                        int n = send(vm->tcpc_sock,
                                     (const char *)(vm->ram + vm->tcpc_addr + sent),
                                     (int)(vm->tcpc_len - sent), 0);
                        if (n > 0) { sent += (uint32_t)n; }
                        else if (WSAGetLastError() == WSAEWOULDBLOCK) { Sleep(2); tries++; }
                        else { tcpc_close(vm); break; }
                    }
                    vm->tcpc_len = sent;
                } else {
                    vm->tcpc_len = 0;
                }
            } else if (val == 3u) {
                /* Outbound TCP RECV */
                if (vm->tcpc_sock == INVALID_SOCKET) {
                    vm->tcpc_len = 0xFFFFFFFFu;
                } else {
                    uint32_t cap = vm->tcpc_len;
                    if (cap > TCP_MAX_BUF) cap = TCP_MAX_BUF;
                    if (cap == 0 || vm->tcpc_addr + cap > RAM_SIZE) {
                        vm->tcpc_len = 0;
                    } else {
                        int n = recv(vm->tcpc_sock, (char *)(vm->ram + vm->tcpc_addr), (int)cap, 0);
                        if (n > 0) {
                            vm->tcpc_len = (uint32_t)n;
                        } else if (n == 0) {
                            tcpc_close(vm);
                            vm->tcpc_len = 0xFFFFFFFFu;
                        } else {
                            int err = WSAGetLastError();
                            if (err == WSAEWOULDBLOCK) vm->tcpc_len = 0;
                            else { tcpc_close(vm); vm->tcpc_len = 0xFFFFFFFFu; }
                        }
                    }
                }
            } else if (val == 4u) {
                tcpc_close(vm);
            }
            break;
        case MMIO_DBG_BP:       cpu->dbg_bp   = val; break;
        case MMIO_DBG_STEP:     cpu->dbg_step = val; break;
        case MMIO_EXIT:
            vm->exit_code = (int)val;
            vm->halted = 1;
            break;
        default: break;
    }
}

/* --- Fault Diagnostics --- */
static void vm_fault(VM *vm, Core *cpu, const char *reason, uint32_t addr) {
    fprintf(stderr, "\n[zsvm] CPU%u FAULT: %s at addr=0x%08X (PC=0x%08X, cycles=%I64u)\n",
            cpu->id, reason, addr, cpu->pc, (unsigned long long)cpu->cycles);
    for (int i = 0; i < 16; i++) {
        fprintf(stderr, "  R%-2d=0x%08X%s", i, cpu->r[i], ((i & 3) == 3) ? "\n" : "");
    }
    vm->halted = 1;
    vm->exit_code = 2;
}

/* --- Hardware MMU Translation & Fault Dispatch --- */
static int raise_user_fault(Core *cpu, uint32_t cause, uint32_t bad_addr) {
    if (cpu->priv_mode == PRIV_USER && cpu->fault_vec != 0 && !(cpu->fault_vec & 3u) && cpu->fault_vec < RAM_SIZE) {
        cpu->prev_priv = cpu->priv_mode;
        cpu->priv_mode = PRIV_KERN;
        cpu->irq_enable = 0;
        cpu->epc = cpu->pc;
        cpu->fault_addr = bad_addr;
        cpu->irq_cause = cause;
        cpu->pc = cpu->fault_vec;
        cpu->trapped_inst = 1;
        return 1;
    }
    return 0;
}

static int mmu_translate(VM *vm, Core *cpu, uint32_t vaddr, int is_write, uint32_t *out_pa) {
    if (!cpu->mmu_en || cpu->priv_mode == PRIV_KERN) {
        *out_pa = vaddr;
        return 1;
    }
    if (vaddr >= USER_VA_LIMIT || cpu->ptbr + 4096u > RAM_SIZE) {
        if (!raise_user_fault(cpu, 3u, vaddr)) vm_fault(vm, cpu, "User VA out of bounds", vaddr);
        return 0;
    }
    uint32_t vpn = vaddr >> 12;
    uint32_t pte = read_u32_le(vm->ram + cpu->ptbr + (vpn << 2));
    if (!(pte & PTE_V) || !(pte & PTE_U) || (is_write && !(pte & PTE_W))) {
        if (!raise_user_fault(cpu, 3u, vaddr)) vm_fault(vm, cpu, "Page fault", vaddr);
        return 0;
    }
    uint32_t pa_base = pte & 0xFFFFF000u;
    uint32_t pa = pa_base | (vaddr & 0xFFFu);
    if (pa >= RAM_SIZE) {
        if (!raise_user_fault(cpu, 3u, vaddr)) vm_fault(vm, cpu, "Translated PA out of bounds", pa);
        return 0;
    }
    /* Populate Direct Software TLB for subsequent instant lookups & JIT! */
    cpu->tlb_r[vpn] = vm->ram + pa_base;
    if (pte & PTE_W) cpu->tlb_w[vpn] = vm->ram + pa_base;
    else             cpu->tlb_w[vpn] = NULL;
    *out_pa = pa;
    return 1;
}

static inline uint32_t mem_load(VM *vm, Core *cpu, uint32_t addr, int width, int is_signed) {
    if (!cpu->mmu_en || cpu->priv_mode == PRIV_KERN) {
        if (addr >= MMIO_BASE && addr < MMIO_END) {
            return mmio_read(vm, cpu, addr);
        }
        if (addr + (uint32_t)width > RAM_SIZE) {
            vm_fault(vm, cpu, "Load out of bounds", addr);
            return 0;
        }
        const uint8_t *p = vm->ram + addr;
        if (width == 4) return read_u32_le(p);
        if (width == 2) {
            uint16_t v = (uint16_t)p[0] | ((uint16_t)p[1] << 8);
            return is_signed ? (uint32_t)(int32_t)(int16_t)v : (uint32_t)v;
        }
        uint8_t v = p[0];
        return is_signed ? (uint32_t)(int32_t)(int8_t)v : (uint32_t)v;
    }
    if (addr < USER_VA_LIMIT) {
        uint8_t *pg = cpu->tlb_r[addr >> 12];
        uint32_t off = addr & 0xFFFu;
        if (pg && off + (uint32_t)width <= 4096u) {
            const uint8_t *p = pg + off;
            if (width == 4) return read_u32_le(p);
            if (width == 2) {
                uint16_t v = (uint16_t)p[0] | ((uint16_t)p[1] << 8);
                return is_signed ? (uint32_t)(int32_t)(int16_t)v : (uint32_t)v;
            }
            uint8_t v = p[0];
            return is_signed ? (uint32_t)(int32_t)(int8_t)v : (uint32_t)v;
        }
    }
    uint32_t pa = 0;
    if (!mmu_translate(vm, cpu, addr, 0, &pa)) return 0;
    if (pa + (uint32_t)width > RAM_SIZE) {
        vm_fault(vm, cpu, "Load out of bounds", pa);
        return 0;
    }
    const uint8_t *p = vm->ram + pa;
    if (width == 4) return read_u32_le(p);
    if (width == 2) {
        uint16_t v = (uint16_t)p[0] | ((uint16_t)p[1] << 8);
        return is_signed ? (uint32_t)(int32_t)(int16_t)v : (uint32_t)v;
    }
    uint8_t v = p[0];
    return is_signed ? (uint32_t)(int32_t)(int8_t)v : (uint32_t)v;
}

static inline void mem_store(VM *vm, Core *cpu, uint32_t addr, uint32_t val, int width) {
    if (!cpu->mmu_en || cpu->priv_mode == PRIV_KERN) {
        if (addr >= MMIO_BASE && addr < MMIO_END) {
            mmio_write(vm, cpu, addr, val);
            return;
        }
        if (addr + (uint32_t)width > RAM_SIZE) {
            vm_fault(vm, cpu, "Store out of bounds", addr);
            return;
        }
        uint8_t *p = vm->ram + addr;
        if (width == 4) {
            write_u32_le(p, val);
        } else if (width == 2) {
            p[0] = (uint8_t)(val & 0xFF);
            p[1] = (uint8_t)((val >> 8) & 0xFF);
        } else {
            p[0] = (uint8_t)(val & 0xFF);
        }
        /* Page Table Modification -> Coherent TLB Invalidation; Executed Code Page Overwrite -> JIT Invalidation */
        if (addr >= 0x00190000u && addr < 0x001B0000u) {
            __atomic_add_fetch(&vm->tlb_global_gen, 1u, __ATOMIC_RELEASE);
        }
        if (vm->jit_exec_page[addr >> 12]) {
            vm->jit_exec_page[addr >> 12] = 0;
            __atomic_add_fetch(&vm->jit_global_gen, 1u, __ATOMIC_RELEASE);
        }
        return;
    }
    if (addr < USER_VA_LIMIT) {
        uint8_t *pg = cpu->tlb_w[addr >> 12];
        uint32_t off = addr & 0xFFFu;
        if (pg && off + (uint32_t)width <= 4096u) {
            uint8_t *p = pg + off;
            if (width == 4) write_u32_le(p, val);
            else if (width == 2) { p[0] = (uint8_t)(val & 0xFF); p[1] = (uint8_t)((val >> 8) & 0xFF); }
            else p[0] = (uint8_t)(val & 0xFF);
            return;
        }
    }
    uint32_t pa = 0;
    if (!mmu_translate(vm, cpu, addr, 1, &pa)) return;
    if (pa + (uint32_t)width > RAM_SIZE) {
        vm_fault(vm, cpu, "Store out of bounds", pa);
        return;
    }
    uint8_t *p = vm->ram + pa;
    if (width == 4) {
        write_u32_le(p, val);
    } else if (width == 2) {
        p[0] = (uint8_t)(val & 0xFF);
        p[1] = (uint8_t)((val >> 8) & 0xFF);
    } else {
        p[0] = (uint8_t)(val & 0xFF);
    }
}

/* --- Single-Core Instruction Step (TLB + Native x86-64/SSE2 JIT + Exact Fallback) --- */
static void step_core(VM *vm, Core *cpu, int max_steps) {
    int s = 0;
    if (cpu->tlb_gen != __atomic_load_n(&vm->tlb_global_gen, __ATOMIC_ACQUIRE)) {
        core_flush_tlb(vm, cpu);
    }
#if ZS32_HAS_JIT
    uint32_t g_jit_gen = __atomic_load_n(&vm->jit_global_gen, __ATOMIC_ACQUIRE);
    if (cpu->jit.gen != g_jit_gen) {
        jit_core_flush(&cpu->jit, g_jit_gen);
    }
#endif
    while (s < max_steps && !__atomic_load_n(&vm->halted, __ATOMIC_RELAXED) && __atomic_load_n(&cpu->active, __ATOMIC_RELAXED)) {
        if (cpu->idle_hint) {
            if (!vm->use_mt) {
                /* Skip idle spin completely in deterministic ST mode until normal irq_period expires! */
                int skip = max_steps - s;
                if (cpu->irq_enable && cpu->irq_period > 0) {
                    if (cpu->irq_counter + (uint32_t)skip >= cpu->irq_period) {
                        cpu->irq_counter = cpu->irq_period;
                        cpu->idle_hint = 0;
                    } else {
                        cpu->irq_counter += (uint32_t)skip;
                        return;
                    }
                } else {
                    cpu->idle_hint = 0;
                    return;
                }
            } else {
                return;
            }
        }
        if (vm->max_cycles > 0 && vm->total_cycles >= vm->max_cycles) {
            fprintf(stderr, "[zsvm] Watchdog: exceeded %I64u cycles (CPU%u PC=0x%08X)\n",
                    (unsigned long long)vm->max_cycles, cpu->id, cpu->pc);
            vm->exit_code = 3;
            vm->halted = 1;
            return;
        }
        /* Hardware Preemptive Timer Interrupt check */
        if (cpu->irq_enable && cpu->irq_period > 0 && cpu->irq_vec != 0) {
            if (cpu->irq_counter >= cpu->irq_period) {
                cpu->irq_counter = 0;
                cpu->irq_enable = 0;
                cpu->prev_priv = cpu->priv_mode;
                cpu->priv_mode = PRIV_KERN;
                cpu->epc = cpu->pc;
                cpu->irq_cause = 1;
                cpu->pc = cpu->irq_vec;
            }
        }

        if (cpu->pc & 3u) {
            if (!raise_user_fault(cpu, 3u, cpu->pc)) vm_fault(vm, cpu, "Unaligned PC", cpu->pc);
            continue;
        }
        /* Hardware Breakpoint Trap check (PRIV_USER only, cause=6) */
        if (cpu->priv_mode == PRIV_USER && cpu->dbg_bp != 0 && cpu->pc == cpu->dbg_bp) {
            if (cpu->dbg_step & 2u) {
                cpu->dbg_step &= ~2u; /* Execute this instruction once without re-trapping */
            } else if (raise_user_fault(cpu, 6u, cpu->pc)) {
                continue;
            }
        }

        /* Fast Instruction Fetch Address Translation (Direct TLB -> MMU) */
        uint32_t pc_pa = 0;
        uint32_t is_user = (cpu->mmu_en && cpu->priv_mode == PRIV_USER) ? 1u : 0u;
        cpu->trapped_inst = 0;
        if (!is_user) {
            pc_pa = cpu->pc;
        } else {
            uint8_t *pg = (cpu->pc < USER_VA_LIMIT) ? cpu->tlb_r[cpu->pc >> 12] : NULL;
            if (pg) {
                pc_pa = (uint32_t)(pg - vm->ram) | (cpu->pc & 0xFFFu);
            } else {
                if (!mmu_translate(vm, cpu, cpu->pc, 0, &pc_pa)) {
                    if (cpu->trapped_inst) continue;
                    return;
                }
            }
        }
        if (pc_pa + 4u > RAM_SIZE) {
            vm_fault(vm, cpu, "Invalid PC", pc_pa);
            return;
        }

#if ZS32_HAS_JIT
        /* Native x86-64 + SSE2 Basic-Block JIT Fast Path! */
        if (!vm->no_jit && !vm->trace && cpu->dbg_bp == 0 && (cpu->dbg_step & 1u) == 0) {
            int budget = max_steps - s;
            if (cpu->irq_enable && cpu->irq_period > 0 && cpu->irq_vec != 0) {
                int to_irq = (int)(cpu->irq_period - cpu->irq_counter);
                if (to_irq < budget) budget = to_irq;
            }
            if (vm->max_cycles > 0) {
                uint64_t rem_c = (vm->max_cycles > vm->total_cycles) ? (vm->max_cycles - vm->total_cycles) : 0;
                if (rem_c < (uint64_t)budget) budget = (int)rem_c;
            }
            if (budget > 1) {
                uint32_t slot = (pc_pa >> 2) & (JIT_SLOTS - 1u);
                JitEntry *ent = &cpu->jit.slots[slot];
                if (!ent->fn || ent->tag_pa != pc_pa || ent->tag_mode != is_user || ent->gen != cpu->jit.gen) {
                    ent = jit_compile_block(
                        &cpu->jit, vm->ram, RAM_SIZE, cpu->pc, pc_pa, is_user, cpu->jit.gen,
                        (uint32_t)offsetof(Core, pc), (uint32_t)offsetof(Core, r),
                        (uint32_t)offsetof(Core, tlb_r), (uint32_t)offsetof(Core, tlb_w),
                        (uint32_t)offsetof(VM, ram)
                    );
                    if (ent && ent->fn) {
                        vm->jit_exec_page[pc_pa >> 12] = 1;
                    }
                }
                if (ent && ent->fn && ent->inst_cnt <= budget) {
                    int done = ent->fn(cpu, vm);
                    if (done > 0) {
                        cpu->cycles += (uint64_t)done;
                        if (!vm->use_mt) vm->total_cycles += (uint64_t)done;
                        if (cpu->irq_enable && cpu->irq_period > 0 && cpu->irq_vec != 0) {
                            cpu->irq_counter += (uint32_t)done;
                        }
                        s += done;
                        continue;
                    }
                }
            }
        }
#endif

        if (cpu->irq_enable && cpu->irq_period > 0 && cpu->irq_vec != 0) {
            cpu->irq_counter++;
        }

        uint32_t inst = read_u32_le(vm->ram + pc_pa);
        uint32_t op   = (inst >> 26) & 0x3Fu;
        uint32_t rd   = (inst >> 22) & 0x0Fu;
        uint32_t rs1  = (inst >> 18) & 0x0Fu;
        uint32_t rs2  = (inst >> 14) & 0x0Fu;
        uint32_t u14  = inst & 0x3FFFu;
        int32_t  s14  = sext14(u14);

        uint32_t cur_pc = cpu->pc;
        if (vm->trace && !vm->trace_fp) {
            fprintf(stderr, "C%u PC=%06X INST=%08X op=%02X rd=%u rs1=%u(%08X) rs2=%u(%08X) s14=%d\n",
                    cpu->id, cpu->pc, inst, op, rd, rs1, cpu->r[rs1], rs2, cpu->r[rs2], s14);
        }

        uint32_t next_pc = cpu->pc + 4;
        uint32_t res = 0;
        int write_rd = 0;

        switch (op) {
            case OP_HALT:
                if (!raise_user_fault(cpu, 4u, cpu->pc)) {
                    if (cpu->id == 0) vm->halted = 1;
                    else cpu->active = 0;
                }
                break;

            /* R-type ALU */
            case OP_ADD:  res = cpu->r[rs1] + cpu->r[rs2]; write_rd = 1; break;
            case OP_SUB:  res = cpu->r[rs1] - cpu->r[rs2]; write_rd = 1; break;
            case OP_MUL:  res = (uint32_t)((int32_t)cpu->r[rs1] * (int32_t)cpu->r[rs2]); write_rd = 1; break;
            case OP_DIV: {
                int32_t a = (int32_t)cpu->r[rs1], b = (int32_t)cpu->r[rs2];
                res = (b == 0) ? 0u : (a == INT32_MIN && b == -1) ? (uint32_t)INT32_MIN : (uint32_t)(a / b);
                write_rd = 1; break;
            }
            case OP_MOD: {
                int32_t a = (int32_t)cpu->r[rs1], b = (int32_t)cpu->r[rs2];
                res = (b == 0) ? 0u : (a == INT32_MIN && b == -1) ? 0u : (uint32_t)(a % b);
                write_rd = 1; break;
            }
            case OP_UDIV: {
                uint32_t a = cpu->r[rs1], b = cpu->r[rs2];
                res = (b == 0) ? 0u : (a / b);
                write_rd = 1; break;
            }
            case OP_UMOD: {
                uint32_t a = cpu->r[rs1], b = cpu->r[rs2];
                res = (b == 0) ? 0u : (a % b);
                write_rd = 1; break;
            }
            case OP_AND:  res = cpu->r[rs1] & cpu->r[rs2]; write_rd = 1; break;
            case OP_OR:   res = cpu->r[rs1] | cpu->r[rs2]; write_rd = 1; break;
            case OP_XOR:  res = cpu->r[rs1] ^ cpu->r[rs2]; write_rd = 1; break;
            case OP_SHL:  res = cpu->r[rs1] << (cpu->r[rs2] & 31u); write_rd = 1; break;
            case OP_SHR:  res = cpu->r[rs1] >> (cpu->r[rs2] & 31u); write_rd = 1; break;
            case OP_SAR:  res = (uint32_t)((int32_t)cpu->r[rs1] >> (cpu->r[rs2] & 31u)); write_rd = 1; break;
            case OP_SLT:  res = ((int32_t)cpu->r[rs1] < (int32_t)cpu->r[rs2]) ? 1u : 0u; write_rd = 1; break;
            case OP_SLTU: res = (cpu->r[rs1] < cpu->r[rs2]) ? 1u : 0u; write_rd = 1; break;
            case OP_SEQ:  res = (cpu->r[rs1] == cpu->r[rs2]) ? 1u : 0u; write_rd = 1; break;
            case OP_SNE:  res = (cpu->r[rs1] != cpu->r[rs2]) ? 1u : 0u; write_rd = 1; break;

            /* I-type ALU */
            case OP_ADDI: res = (uint32_t)((int32_t)cpu->r[rs1] + s14); write_rd = 1; break;
            case OP_ANDI: res = cpu->r[rs1] & u14; write_rd = 1; break;
            case OP_ORI:  res = cpu->r[rs1] | u14; write_rd = 1; break;
            case OP_XORI: res = cpu->r[rs1] ^ u14; write_rd = 1; break;
            case OP_SHLI: res = cpu->r[rs1] << (u14 & 31u); write_rd = 1; break;
            case OP_SHRI: res = cpu->r[rs1] >> (u14 & 31u); write_rd = 1; break;
            case OP_SARI: res = (uint32_t)((int32_t)cpu->r[rs1] >> (u14 & 31u)); write_rd = 1; break;
            case OP_SLTI: res = ((int32_t)cpu->r[rs1] < s14) ? 1u : 0u; write_rd = 1; break;

            /* U-type */
            case OP_LUI:  res = (inst & 0x3FFFFu) << 14; write_rd = 1; break;

            /* Loads */
            case OP_LDW:  res = mem_load(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), 4, 0); write_rd = 1; break;
            case OP_LDH:  res = mem_load(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), 2, 1); write_rd = 1; break;
            case OP_LDHU: res = mem_load(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), 2, 0); write_rd = 1; break;
            case OP_LDB:  res = mem_load(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), 1, 1); write_rd = 1; break;
            case OP_LDBU: res = mem_load(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), 1, 0); write_rd = 1; break;

            /* Stores */
            case OP_STW:  mem_store(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), cpu->r[rd], 4); break;
            case OP_STH:  mem_store(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), cpu->r[rd], 2); break;
            case OP_STB:  mem_store(vm, cpu, (uint32_t)((int32_t)cpu->r[rs1] + s14), cpu->r[rd], 1); break;

            /* Branches */
            case OP_BEQ:  if (cpu->r[rd] == cpu->r[rs1]) next_pc = (uint32_t)((int32_t)cpu->pc + (s14 << 2)); break;
            case OP_BNE:  if (cpu->r[rd] != cpu->r[rs1]) next_pc = (uint32_t)((int32_t)cpu->pc + (s14 << 2)); break;
            case OP_BLT:  if ((int32_t)cpu->r[rd] <  (int32_t)cpu->r[rs1]) next_pc = (uint32_t)((int32_t)cpu->pc + (s14 << 2)); break;
            case OP_BGE:  if ((int32_t)cpu->r[rd] >= (int32_t)cpu->r[rs1]) next_pc = (uint32_t)((int32_t)cpu->pc + (s14 << 2)); break;
            case OP_BLTU: if (cpu->r[rd] <  cpu->r[rs1]) next_pc = (uint32_t)((int32_t)cpu->pc + (s14 << 2)); break;
            case OP_BGEU: if (cpu->r[rd] >= cpu->r[rs1]) next_pc = (uint32_t)((int32_t)cpu->pc + (s14 << 2)); break;

            /* Jumps */
            case OP_JAL: {
                int32_t s22 = sext22(inst & 0x3FFFFFu);
                res = next_pc;
                write_rd = 1;
                next_pc = (uint32_t)((int32_t)cpu->pc + (s22 << 2));
                break;
            }
            case OP_JALR: {
                uint32_t target = (uint32_t)((int32_t)cpu->r[rs1] + s14) & ~3u;
                res = next_pc;
                write_rd = 1;
                next_pc = target;
                break;
            }

            /* Hardware System Call Trap */
            case OP_ECALL: {
                if (cpu->trap_vec == 0 || (cpu->trap_vec & 3u) || cpu->trap_vec >= RAM_SIZE) {
                    vm_fault(vm, cpu, "ECALL with unset trap vector", cpu->trap_vec);
                } else {
                    cpu->prev_irq_en = cpu->irq_enable;
                    cpu->prev_priv = cpu->priv_mode;
                    cpu->priv_mode = PRIV_KERN;
                    cpu->irq_enable = 0;
                    cpu->irq_cause = 2;
                    cpu->r[15] = next_pc;
                    next_pc = cpu->trap_vec;
                }
                break;
            }

            /* Hardware Interrupt / Privilege Return */
            case OP_ERET: {
                if (cpu->priv_mode == PRIV_USER) {
                    raise_user_fault(cpu, 4u, cpu->pc);
                } else {
                    cpu->priv_mode = cpu->next_priv;
                    cpu->irq_enable = 1;
                    next_pc = cpu->epc;
                }
                break;
            }

            /* ZS-32 v9.0 Hardware IEEE-754 Single-Precision FPU (Zfinx GPR) */
            case OP_FADD:
                res = f2u(u2f(cpu->r[rs1]) + u2f(cpu->r[rs2]));
                write_rd = 1; break;
            case OP_FSUB:
                res = f2u(u2f(cpu->r[rs1]) - u2f(cpu->r[rs2]));
                write_rd = 1; break;
            case OP_FMUL:
                res = f2u(u2f(cpu->r[rs1]) * u2f(cpu->r[rs2]));
                write_rd = 1; break;
            case OP_FDIV: {
                float b = u2f(cpu->r[rs2]);
                res = (b == 0.0f) ? 0u : f2u(u2f(cpu->r[rs1]) / b);
                write_rd = 1; break;
            }
            case OP_FSQRT: {
                float a = u2f(cpu->r[rs1]);
                res = (a <= 0.0f) ? 0u : f2u(sqrtf(a));
                write_rd = 1; break;
            }
            case OP_ITOF:
                res = f2u((float)(int32_t)cpu->r[rs1]);
                write_rd = 1; break;
            case OP_FTOI:
                res = (uint32_t)(int32_t)u2f(cpu->r[rs1]);
                write_rd = 1; break;
            case OP_FLT:
                res = (u2f(cpu->r[rs1]) < u2f(cpu->r[rs2])) ? 1u : 0u;
                write_rd = 1; break;

            /* HCR-003: 128-bit 4-wide IEEE-754 SIMD Vector Instructions (0x35..0x39) */
            case OP_VADD4:
            case OP_VSUB4:
            case OP_VMUL4: {
                uint32_t ad = cpu->r[rd], aa = cpu->r[rs1], ab = cpu->r[rs2];
                for (uint32_t k = 0; k < 4u && !cpu->trapped_inst; k++) {
                    float a = u2f(mem_load(vm, cpu, aa + k * 4u, 4, 0));
                    if (cpu->trapped_inst) break;
                    float b = u2f(mem_load(vm, cpu, ab + k * 4u, 4, 0));
                    if (cpu->trapped_inst) break;
                    float r = (op == OP_VADD4) ? (a + b) : (op == OP_VSUB4) ? (a - b) : (a * b);
                    mem_store(vm, cpu, ad + k * 4u, f2u(r), 4);
                }
                break;
            }
            case OP_VDOT4: {
                uint32_t aa = cpu->r[rs1], ab = cpu->r[rs2];
                float acc = 0.0f;
                for (uint32_t k = 0; k < 4u && !cpu->trapped_inst; k++) {
                    float a = u2f(mem_load(vm, cpu, aa + k * 4u, 4, 0));
                    if (cpu->trapped_inst) break;
                    float b = u2f(mem_load(vm, cpu, ab + k * 4u, 4, 0));
                    if (cpu->trapped_inst) break;
                    acc += a * b;
                }
                if (!cpu->trapped_inst) { res = f2u(acc); write_rd = 1; }
                break;
            }
            case OP_VSCALE4: {
                uint32_t ad = cpu->r[rd], aa = cpu->r[rs1];
                float sc = u2f(cpu->r[rs2]);
                for (uint32_t k = 0; k < 4u && !cpu->trapped_inst; k++) {
                    float a = u2f(mem_load(vm, cpu, aa + k * 4u, 4, 0));
                    if (cpu->trapped_inst) break;
                    mem_store(vm, cpu, ad + k * 4u, f2u(a * sc), 4);
                }
                break;
            }

            default:
                if (!raise_user_fault(cpu, 4u, op)) vm_fault(vm, cpu, "Illegal opcode", op);
                break;
        }

        if (!cpu->trapped_inst) {
            if (write_rd && rd != 0) cpu->r[rd] = res;
            cpu->r[0] = 0;
            if (vm->trace_fp && (vm->trace_max == 0 || vm->trace_count < vm->trace_max)) {
                fprintf(vm->trace_fp, "C%u PC=%06X INST=%08X OP=%02X W=%d RD=%02u VAL=%08X NEXT=%06X\n",
                        cpu->id, cur_pc, inst, op, (write_rd && rd != 0) ? 1 : 0, rd,
                        (write_rd && rd != 0) ? cpu->r[rd] : 0u, next_pc);
                vm->trace_count++;
            }
            cpu->pc = next_pc;
            /* Hardware Single-Step Trap check (PRIV_USER only, cause=5 after 1 inst!) */
            if (cpu->priv_mode == PRIV_USER && (cpu->dbg_step & 1u)) {
                cpu->dbg_step = 0u;
                raise_user_fault(cpu, 5u, cpu->pc);
            }
        }
        cpu->cycles++;
        if (!vm->use_mt) vm->total_cycles++;
        s++;
    }
}

/* --- 16-Core Symmetric SMP Execution Loop (ZS-32 v14.0 HYPERION: MT + JIT) --- */
static void vm_run(VM *vm) {
    uint64_t msg_tick = 0;
    while (!__atomic_load_n(&vm->halted, __ATOMIC_RELAXED)) {
        if (vm->use_mt) {
            /* True Multi-Threaded Host SMP: Core 0 runs on main thread while AP Cores 1..15 run in parallel! */
            step_core(vm, &vm->cores[0], 8192);
            if (!vm->headless && (++msg_tick & 31u) == 0u) {
                MSG msg;
                while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
                    TranslateMessage(&msg);
                    DispatchMessageW(&msg);
                }
            }
            continue;
        }

        int any_ap = 0;
        for (int c = 1; c < MAX_CORES; c++) {
            if (vm->cores[c].active) { any_ap = 1; break; }
        }
        if (any_ap) {
            /* Deterministic Interleaved SMP (for --headless verification; 256-cycle quanta + idle skip!) */
            step_core(vm, &vm->cores[0], 256);
            for (int c = 1; c < MAX_CORES && !vm->halted; c++) {
                if (vm->cores[c].active) {
                    step_core(vm, &vm->cores[c], 256);
                }
            }
        } else {
            step_core(vm, &vm->cores[0], 8192);
        }

        if (!vm->headless && (++msg_tick & 63u) == 0u) {
            MSG msg;
            while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
        }
    }
}

/* --- Front-Panel Hex Loader (Stage 0 Bootstrap Only) --- */
static int hex_val(int c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int load_hex_rom(VM *vm, const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) { fprintf(stderr, "[zsvm] Cannot open hex ROM: %s\n", path); return -1; }
    uint32_t addr = 0;
    int hi = -1, c;
    while ((c = fgetc(f)) != EOF) {
        if (c == '#' || c == ';') { while ((c = fgetc(f)) != EOF && c != '\n') {} continue; }
        int v = hex_val(c);
        if (v < 0) continue;
        if (hi < 0) hi = v;
        else {
            if (addr >= 0x00100000u) { fclose(f); return -1; }
            vm->ram[addr++] = (uint8_t)((hi << 4) | v);
            hi = -1;
        }
    }
    fclose(f);
    return (int)addr;
}

static int load_bin_rom(VM *vm, const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) { fprintf(stderr, "[zsvm] Cannot open binary ROM: %s\n", path); return -1; }
    size_t n = fread(vm->ram, 1, 0x00100000u, f);
    fclose(f);
    return (int)n;
}

static void parse_key_script(VM *vm, const char *spec) {
    const char *p = spec;
    while (*p && vm->key_script_count < 64) {
        char *end = NULL;
        uint32_t a = (uint32_t)strtoul(p, &end, 0), b = a, m = 0;
        if (*end == '-') b = (uint32_t)strtoul(end + 1, &end, 0);
        if (*end == ':') m = (uint32_t)strtoul(end + 1, &end, 0);
        vm->key_scripts[vm->key_script_count].start_frame = a;
        vm->key_scripts[vm->key_script_count].end_frame = b;
        vm->key_scripts[vm->key_script_count].mask = m;
        vm->key_script_count++;
        p = (*end == ',') ? end + 1 : end;
    }
}

static void parse_mouse_script(VM *vm, const char *spec) {
    /* Format: "f1-f2:x:y:btn,..." */
    const char *p = spec;
    while (*p && vm->mouse_script_count < 64) {
        char *end = NULL;
        uint32_t a = (uint32_t)strtoul(p, &end, 0), b = a;
        int32_t x = 0, y = 0;
        uint32_t btn = 0;
        if (*end == '-') b = (uint32_t)strtoul(end + 1, &end, 0);
        if (*end == ':') x = (int32_t)strtol(end + 1, &end, 0);
        if (*end == ':') y = (int32_t)strtol(end + 1, &end, 0);
        if (*end == ':') btn = (uint32_t)strtoul(end + 1, &end, 0);
        vm->mouse_scripts[vm->mouse_script_count].start_frame = a;
        vm->mouse_scripts[vm->mouse_script_count].end_frame = b;
        vm->mouse_scripts[vm->mouse_script_count].x = x;
        vm->mouse_scripts[vm->mouse_script_count].y = y;
        vm->mouse_scripts[vm->mouse_script_count].btn = btn;
        vm->mouse_script_count++;
        p = (*end == ',') ? end + 1 : end;
    }
}

static void parse_type_script(VM *vm, const char *spec) {
    /* Format: "frame:text" (can pass --type multiple times) */
    if (vm->type_script_count >= 32) return;
    char *end = NULL;
    uint32_t f = (uint32_t)strtoul(spec, &end, 0);
    if (*end == ':') end++;
    vm->type_scripts[vm->type_script_count].frame = f;
    strncpy(vm->type_scripts[vm->type_script_count].text, end, 127);
    vm->type_scripts[vm->type_script_count].text[127] = 0;
    vm->type_scripts[vm->type_script_count].sent = 0;
    vm->type_script_count++;
}

int main(int argc, char **argv) {
    VM *vm = &g_vm;
    memset(vm, 0, sizeof(*vm));
    vm->ram  = (uint8_t *)VirtualAlloc(NULL, RAM_SIZE,  MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    vm->disk = (uint8_t *)VirtualAlloc(NULL, DISK_SIZE, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (!vm->ram || !vm->disk) {
        fprintf(stderr, "[zsvm] VirtualAlloc failed for 512MB RAM / 128MB Disk!\n");
        return 1;
    }
    vm->scale = 3;
    for (int c = 0; c < MAX_CORES; c++) {
        vm->cores[c].id = (uint32_t)c;
        vm->cores[c].active = (c == 0) ? 1 : 0;
#if ZS32_HAS_JIT
        jit_core_init(&vm->cores[c].jit);
#endif
    }
    vm->cores[0].r[14] = INITIAL_SP;
    vm->smp_sel = 1u;
    vm->prng = 0x2468ACE1u;
    vm->mouse_x = 160;
    vm->mouse_y = 100;
    vm->disp_mode = 0u;
    vm->disp_w    = VRAM_W;
    vm->disp_h    = VRAM_H;
    vm->disp_vram = VRAM_BASE;
    audio_reset_state(&vm->audio);

    const char *rom_path = NULL;
    const char *out_path = NULL;
    int load_hex = 0;
    int force_mt = -1;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--headless") == 0) vm->headless = 1;
        else if (strcmp(argv[i], "--hd") == 0) vm->boot_disp_pref = 2u;
        else if (strcmp(argv[i], "--legacy-640") == 0) vm->boot_disp_pref = 1u;
        else if (strcmp(argv[i], "--mt") == 0) force_mt = 1;
        else if (strcmp(argv[i], "--st") == 0) force_mt = 0;
        else if (strcmp(argv[i], "--no-jit") == 0) vm->no_jit = 1;
        else if (strcmp(argv[i], "--load-hex") == 0) load_hex = 1;
        else if (strcmp(argv[i], "--trace") == 0) vm->trace = 1;
        else if (strcmp(argv[i], "--fpga-mode") == 0) vm->fpga_mode = 1;
        else if (strcmp(argv[i], "--trace-file") == 0 && i + 1 < argc) {
            const char *tfp = argv[++i];
            vm->trace_fp = fopen(tfp, "w");
            if (!vm->trace_fp) { fprintf(stderr, "[zsvm] Cannot open trace file: %s\n", tfp); return 1; }
            vm->trace = 1;
            vm->no_jit = 1;
            if (vm->trace_max == 0) vm->trace_max = 50000ULL;
        }
        else if (strcmp(argv[i], "--trace-max") == 0 && i + 1 < argc) vm->trace_max = strtoull(argv[++i], NULL, 0);
        else if (strcmp(argv[i], "--no-audio") == 0) vm->no_audio = 1;
        else if (strcmp(argv[i], "--in") == 0 && i + 1 < argc) {
            if (vm->in_path_count < 32) vm->in_paths[vm->in_path_count++] = argv[++i];
        } else if (strcmp(argv[i], "--out") == 0 && i + 1 < argc) out_path = argv[++i];
        else if (strcmp(argv[i], "--disk") == 0 && i + 1 < argc) vm->disk_path = argv[++i];
        else if (strcmp(argv[i], "--dump-fb") == 0 && i + 1 < argc) vm->dump_fb_path = argv[++i];
        else if (strcmp(argv[i], "--max-frames") == 0 && i + 1 < argc) vm->max_frames = (uint32_t)strtoul(argv[++i], NULL, 0);
        else if (strcmp(argv[i], "--max-cycles") == 0 && i + 1 < argc) vm->max_cycles = strtoull(argv[++i], NULL, 0);
        else if (strcmp(argv[i], "--scale") == 0 && i + 1 < argc) {
            vm->scale = atoi(argv[++i]);
            if (vm->scale < 1) vm->scale = 1;
            if (vm->scale > 6) vm->scale = 6;
        } else if (strcmp(argv[i], "--keys") == 0 && i + 1 < argc) parse_key_script(vm, argv[++i]);
        else if (strcmp(argv[i], "--mouse") == 0 && i + 1 < argc) parse_mouse_script(vm, argv[++i]);
        else if (strcmp(argv[i], "--type") == 0 && i + 1 < argc) parse_type_script(vm, argv[++i]);
        else if (strcmp(argv[i], "--net-port") == 0 && i + 1 < argc) vm->net_port = (uint32_t)strtoul(argv[++i], NULL, 0);
        else if (strcmp(argv[i], "--net-peer") == 0 && i + 1 < argc) vm->net_peer = (uint32_t)strtoul(argv[++i], NULL, 0);
        else if (strcmp(argv[i], "--http-port") == 0 && i + 1 < argc) vm->tcp_port = (uint32_t)strtoul(argv[++i], NULL, 0);
        else if (strcmp(argv[i], "--pace-ms") == 0 && i + 1 < argc) vm->pace_ms = (uint32_t)strtoul(argv[++i], NULL, 0);
        else if (argv[i][0] != '-') rom_path = argv[i];
        else { fprintf(stderr, "[zsvm] Unknown option: %s\n", argv[i]); return 1; }
    }
    /* Enable True Multi-Threaded Host SMP automatically in GUI mode (or via --mt)! */
    if (force_mt >= 0) vm->use_mt = force_mt;
    else               vm->use_mt = vm->headless ? 0 : 1;

    if (!rom_path) {
        fprintf(stderr, "Usage: zsvm <rom.bin> [--headless] [--load-hex] [--in file]... [--out file] [--disk img] [--dump-fb out.bmp] [--max-frames N] [--keys spec] [--mouse spec] [--type f:text]\n");
        return 1;
    }

    int rom_bytes = load_hex ? load_hex_rom(vm, rom_path) : load_bin_rom(vm, rom_path);
    if (rom_bytes <= 0) {
        fprintf(stderr, "[zsvm] Empty or failed ROM load: %s\n", rom_path);
        return 1;
    }

    if (out_path) {
        vm->ser_out = fopen(out_path, "wb");
        if (!vm->ser_out) { fprintf(stderr, "[zsvm] Cannot open output: %s\n", out_path); return 1; }
        vm->ser_out_owns = 1;
    } else {
        vm->ser_out = stdout;
    }

    if (vm->disk_path) {
        FILE *df = fopen(vm->disk_path, "rb");
        if (df) { fread(vm->disk, 1, DISK_SIZE, df); fclose(df); }
    }

    QueryPerformanceFrequency(&vm->qpc_freq);
    QueryPerformanceCounter(&vm->qpc_start);
    vm->qpc_last_frame = vm->qpc_start;
    net_init(vm);

    if (!vm->headless) {
        if (gui_init(vm) != 0) { fprintf(stderr, "[zsvm] Failed to create GUI window\n"); return 1; }
    } else {
        update_headless_inputs(vm);
    }

    vm_run(vm);

    /* Gracefully join any spawned host AP core threads */
    __atomic_store_n(&vm->halted, 1, __ATOMIC_RELEASE);
    for (int c = 1; c < MAX_CORES; c++) {
        if (vm->ap_threads[c]) {
            WaitForSingleObject(vm->ap_threads[c], 2000);
            CloseHandle(vm->ap_threads[c]);
            vm->ap_threads[c] = NULL;
        }
    }

    if (vm->dump_fb_path) save_bmp(vm->dump_fb_path, vm->ram + vm->disp_vram, (int)vm->disp_w, (int)vm->disp_h);

    if (vm->disk_path && vm->disk_dirty) {
        /* Smart Sparse-Trimmed Save: full 128 MB virtual disk, trimmed above highest used sector (min 4 MB)! */
        uint32_t last_sec = 8191u; /* >= 4 MB minimum for full legacy compatibility */
        for (uint32_t s = DISK_SECTORS; s > 8192u; s--) {
            const uint64_t *p64 = (const uint64_t *)(vm->disk + (uint64_t)(s - 1u) * SECTOR_SIZE);
            int nz = 0;
            for (int k = 0; k < 64; k++) { if (p64[k] != 0) { nz = 1; break; } }
            if (nz) { last_sec = s - 1u; break; }
        }
        FILE *df = fopen(vm->disk_path, "wb");
        if (df) { fwrite(vm->disk, 1, (size_t)(last_sec + 1u) * SECTOR_SIZE, df); fclose(df); }
    }

    if (vm->ser_in && vm->ser_in_owns) fclose(vm->ser_in);
    if (vm->ser_out && vm->ser_out_owns) fclose(vm->ser_out);
    if (vm->trace_fp) {
        fprintf(stderr, "[zsvm] Golden trace written: %lu instructions\n", (unsigned long)vm->trace_count);
        fclose(vm->trace_fp);
    }

    net_shutdown(vm);
    if (!vm->headless) {
        audio_shutdown(&vm->audio);
        if (vm->hwnd) { ReleaseDC(vm->hwnd, vm->hdc); DestroyWindow(vm->hwnd); }
    }

    return vm->exit_code;
}
