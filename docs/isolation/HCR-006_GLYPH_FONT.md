# Hardware Change Request: HCR-006
**Title**: Hardware 2D Anti-Aliased Vector Font Rasterization Engine (`GLYPH`)
**Requester**: Isolated ZeroOS Autonomous Agent (Release 12 — `GLYPH` + `AURA 3.5`)
**Target MMIO Range**: `0x003F02B8 .. 0x003F02DC` (10 × 32-bit registers, currently unassigned in `/docs/VM_MMIO_MAP.md`)

## 1. Motivation & Software Limitation
ZeroOS 26.0 currently renders all text using a fixed `8×8` monochrome bitmap font (`gfx.z` / `win_gfx.z`). While `HCR-005` (`GFX2`) delivered true frosted-glass blur and anti-aliased rounded rectangles for `AURA 3.0`, software TrueType/Bezier outline rasterization + subpixel alpha compositing at `1280×720` in guest ZLang would exceed the 256 KB kernel ROM budget and frame budget. A dedicated host-accelerated `GLYPH` MMIO unit enables crisp `10px..64px` anti-aliased typography (Regular/Bold, Proportional/Monospace) directly into any 32-bit guest framebuffer (`BACKBUF_HD`, `VRAM_HD`, or user canvas).

## 2. MMIO Register Specification (`0x003F02B8 .. 0x003F02DC`)

| Address | Name | Access | Description |
| :--- | :--- | :---: | :--- |
| `0x003F02B8` | `MMIO_GLYPH_FB` | R/W | Target 32-bit (`0x00RRGGBB`) framebuffer physical base address in Guest RAM |
| `0x003F02BC` | `MMIO_GLYPH_STRIDE` | R/W | Framebuffer row stride in pixels (e.g., `1280`) |
| `0x003F02C0` | `MMIO_GLYPH_X` | R/W | Top-left destination X coordinate in pixels (clamped safely) |
| `0x003F02C4` | `MMIO_GLYPH_Y` | R/W | Top-left destination Y coordinate in pixels (clamped safely) |
| `0x003F02C8` | `MMIO_GLYPH_SIZE` | R/W | Bits `[7:0]`: pixel height (`10..64`, clamped); Bit `16`: `1=Bold`; Bit `17`: `1=Monospace (Consolas)`, `0=Sans (Segoe UI)` |
| `0x003F02CC` | `MMIO_GLYPH_COLOR` | R/W | `0xAARRGGBB` foreground text color (`AA == 0` treated as `255` opaque) |
| `0x003F02D0` | `MMIO_GLYPH_STR` | R/W | Physical Guest RAM address of NUL-terminated ASCII/UTF-8 string (max 256 bytes read) |
| `0x003F02D4` | `MMIO_GLYPH_CMD` | W | `1`: Anti-aliased rasterize & alpha-blend string into `FB_ADDR` (updates `OUT_W`); `2`: Measure pixel width only without drawing (updates `OUT_W`) |
| `0x003F02D8` | `MMIO_GLYPH_OUT_W` | R | Pixel width of the last rendered or measured string |
| `0x003F02DC` | `MMIO_GLYPH_CAPS` | R | Read-only capability magic: `0x474C5950` (`"GLYP"`) |

## 3. Host Implementation Notes (Win32 GDI)
- On `GLYPH_CMD == 1` or `2`:
  - Validate `GLYPH_STR` lies within Guest RAM (`< RAM_SIZE`); read up to 256 bytes until NUL.
  - Clamp `px_size = GLYPH_SIZE & 0xFF` to `[10, 64]`. Weight = `(GLYPH_SIZE & 0x10000) ? FW_BOLD : FW_NORMAL`. Font face = `(GLYPH_SIZE & 0x20000) ? L"Consolas" : L"Segoe UI"`.
  - Use a cached/reusable offscreen Win32 DIB Section + `CreateFontW(..., ANTIALIASED_QUALITY, ...)` to measure (`GetTextExtentPoint32W`) and set `MMIO_GLYPH_OUT_W = sz.cx`.
  - If `GLYPH_CMD == 1`: render white text on black background into the DIB, then for each pixel `(dx, dy)` where coverage `cov > 0`, compute `eff_a = (cov * fg_alpha) / 255` and alpha-blend `(fg_r, fg_g, fg_b)` onto Guest RAM pixel `FB_ADDR + ((y + dy) * stride + (x + dx)) * 4` (with strict bounds checks `< RAM_SIZE` and `x + dx < stride`).
  - Thread-safe / mutex-guarded if accessed from multiple cores.

## 4. Verification Contract
- Guest test ROM: **`/home/test_hcr_006.rom`** (built from `/src/tests/test_hcr_006.z`).
- Checks:
  1. `r32(0x003F02DC) == 0x474C5950` (`GLYPH_CAPS`)
  2. `GLYPH_CMD = 2` (measure `"ZeroOS 26.0"` at `28px Bold`) returns `OUT_W > 80` without modifying target FB pixels
  3. `GLYPH_CMD = 1` (draw `"ZeroOS 26.0"` at `28px Bold`, `0xFF00E5FF`) modifies pixels inside the target region (`non_zero_pixels > 50`) and produces smooth intermediate anti-aliased shades (`aa_shades > 0`, i.e., pixels neither pure black nor pure foreground)
  4. Prints `HCR-006 GLYPH AA VECTOR FONT PASS!` and exits `0`.
