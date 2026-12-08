# VM Hardware Change Request (HCR)

- **HCR ID**: HCR-004
- **Title**: 8-Channel FM/DSP Audio Synthesizer + 16-Band Spectrum + Host Clipboard Bridge
- **Category**: [ ] New ISA Opcode  |  [x] New MMIO Device  |  [ ] VM Limit / Host Backend

## 1. Why Guest-Only Software Cannot Solve This
1. ZeroOS currently only has 4 basic single-waveform channels (`0x003F0040`, `0x003F0140..0x154`) with no FM modulation, no global LPF/reverb DSP bus, and no 16-band real-time frequency spectrum analyzer.
2. Guest code cannot read or write the host OS clipboard (`Win32 OpenClipboard / GetClipboardData / SetClipboardData`) without a host-bridged MMIO peripheral in `vm/zsvm.c`.

## 2. Proposed Hardware Interface
Assigned cleanly in FREE MMIO space (`0x003F0250 .. 0x003F028C`, right after HCR-002 `0x003F0210..0x003F0244`):

### A. 8-Channel FM/DSP Audio & 16-Band Spectrum (`0x003F0250 .. 0x003F026C`)
- `0x003F0250` (`MMIO_DSP_CH_SEL`, **R/W**): Active channel selector `0..7` (masked `& 7`).
- `0x003F0254` (`MMIO_DSP_FREQ`, **R/W**): Selected channel fundamental frequency in Hz (`0..20000`).
- `0x003F0258` (`MMIO_DSP_CTRL`, **R/W**): Selected channel control:
  - `bit [0]`     : `gate` (`1`=active, `0`=muted)
  - `bits [3:1]`  : `wave` (`0`=Sine, `1`=Square, `2`=Saw, `3`=Tri, `4`=Noise, `5`=FM-Sine)
  - `bits [15:8]` : `vol` (`0..255`)
- `0x003F025C` (`MMIO_DSP_FM_MOD`, **R/W**): Selected channel FM params:
  - `bits [7:0]`  : `fm_ratio` (ratio * 16, e.g. `16`=1.0x, `32`=2.0x)
  - `bits [15:8]` : `fm_depth` (`0..255`)
- `0x003F0260` (`MMIO_DSP_FX`, **R/W**): Global DSP FX bus:
  - `bits [7:0]`  : `lpf_cutoff` (`0..255`)
  - `bits [15:8]` : `reverb_mix` (`0..255`)
- `0x003F0264` (`MMIO_DSP_SPEC_IDX`, **R/W**): Spectrum band index `0..15` (log-spaced ~60 Hz .. 8000 Hz).
- `0x003F0268` (`MMIO_DSP_SPEC_VAL`, **R**): Real-time band energy `0..255` for `DSP_SPEC_IDX`.
  - **Headless guarantee**: Even when `--headless` (no audio hardware active), reading `DSP_SPEC_VAL` deterministically synthesizes band energy from active channels (`gate=1, vol>0, freq>0`) including fundamental + FM/harmonic spread so automated tests and headless visualizers always receive accurate non-zero spectrum data.
- `0x003F026C` (`MMIO_DSP_CAPS`, **R**): Constant capability signature **`0x53594D08`** (`"SYM\x08"`).

### B. Host OS Clipboard Bridge (`0x003F0280 .. 0x003F028C`)
- `0x003F0280` (`MMIO_HCLIP_ADDR`, **R/W**): Guest physical RAM buffer address.
- `0x003F0284` (`MMIO_HCLIP_CAP`, **R/W**): Buffer max capacity (read) or byte length (write).
- `0x003F0288` (`MMIO_HCLIP_CMD`, **W**):
  - `1` = Host -> Guest read (`CF_TEXT` copied to `HCLIP_ADDR`, NUL-terminated, length stored in `HCLIP_LEN`).
  - `2` = Guest -> Host write (`HCLIP_CAP` bytes from `HCLIP_ADDR` written to host clipboard `CF_TEXT` + fallback shadow buffer).
- `0x003F028C` (`MMIO_HCLIP_LEN`, **R**): Actual byte count transferred by last command.

### Thread-Safety / Async Behavior
- All DSP register accesses and spectrum queries are lock-free/fast (< 2 microseconds), never blocking Core 0.
- Clipboard bridge copies bounded lengths (clamped to `<= 4096` bytes and within Guest RAM bounds), with an in-VM shadow buffer fallback if Win32 `OpenClipboard` is temporarily unavailable in headless CI.

## 3. Host C Implementation Contract (`vm/zsvm.c`)
```c
typedef struct { uint32_t freq, ctrl, fm_mod; } DspCh;
static DspCh dsp_ch[8];
static uint32_t dsp_ch_sel = 0, dsp_fx = 0x000000FF, dsp_spec_idx = 0;
static uint32_t hclip_addr = 0, hclip_cap = 0, hclip_len = 0;
static char hclip_shadow[4096]; static uint32_t hclip_shadow_len = 0;

// Band center frequencies (Hz): {60,90,130,190,270,380,520,720,1000,1400,1900,2600,3500,4700,6200,8000}
// dsp_calc_band(int b): sum contributions of all 8 channels with (ctrl & 1) && freq > 0:
//   vol = (ctrl >> 8) & 0xFF; wave = (ctrl >> 1) & 7; fm_depth = (fm_mod >> 8) & 0xFF;
//   map freq -> nearest band fb; add vol at fb, vol/2 at fb+-1, harmonic/FM boost at fb+2..fb+3;
//   clamp 0..255.
// MMIO_DSP_CAPS (0x003F026C) returns 0x53594D08u.
// MMIO_HCLIP_CMD=2: copy from Guest RAM[hclip_addr] to hclip_shadow & Win32 SetClipboardData(CF_TEXT).
// MMIO_HCLIP_CMD=1: try Win32 GetClipboardData(CF_TEXT), fallback to hclip_shadow; copy to Guest RAM[hclip_addr] + NUL.
```

## 4. Guest Verification Test
- Test path inside ZeroFS: `/src/tests/test_hcr_004.z` (pre-compiled binary: `/home/test_hcr_004.rom`)
- Expected PASS output: `HCR-004 8CH-DSP + 16-BAND SPECTRUM + CLIPBOARD PASS!`
