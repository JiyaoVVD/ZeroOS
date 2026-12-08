# Hardware Change Request: HCR-007
**Title**: Hardware PNG/JPEG/GIF/BMP Image Decoder & High-Quality Scaler (`IMGDEC`)
**Requester**: Isolated ZeroOS Autonomous Agent (Release 15 — `SPECTRUM` Live Photo Gallery)
**Target MMIO Range**: `0x003F02E0 .. 0x003F0304` (10 × 32-bit registers, currently unassigned in `/docs/VM_MMIO_MAP.md`)

## 1. Motivation & Software Limitation
ZeroOS 26.0 currently only supports uncompressed 24-bit `.bmp` images (`NEBULA` / `PRISM` / `AURA 2.5`), because full DEFLATE/Huffman/DCT PNG & JPEG codecs exceed guest ROM size and frame budgets. Adding a host-accelerated `IMGDEC` MMIO peripheral enables ZeroOS to decode real PNG/JPEG/GIF/BMP files fetched from ZeroFS or live HTTPS (`MERIDIAN` `HCR-002`) directly into 32-bit `0x00RRGGBB` pixel buffers with high-quality scaling.

## 2. MMIO Register Specification (`0x003F02E0 .. 0x003F0304`)

| Address | Name | Access | Description |
| :--- | :--- | :---: | :--- |
| `0x003F02E0` | `MMIO_IMGDEC_SRC_ADDR` | R/W | Physical Guest RAM address of compressed PNG/JPEG/GIF/BMP byte stream |
| `0x003F02E4` | `MMIO_IMGDEC_SRC_LEN` | R/W | Length of compressed byte stream in bytes |
| `0x003F02E8` | `MMIO_IMGDEC_DST_ADDR` | R/W | Physical Guest RAM destination buffer for decoded `0x00RRGGBB` 32-bit pixels |
| `0x003F02EC` | `MMIO_IMGDEC_MAX_W` | R/W | Target output width (`> 0` scales to this width; `0` keeps original width) |
| `0x003F02F0` | `MMIO_IMGDEC_MAX_H` | R/W | Target output height (`> 0` scales to this height; `0` keeps original height) |
| `0x003F02F4` | `MMIO_IMGDEC_CMD` | W | `1`: Synchronously decode (and scale if `MAX_W/H > 0`) into `DST_ADDR`; `2`: Probe original `(W, H)` only without writing pixels |
| `0x003F02F8` | `MMIO_IMGDEC_OUT_W` | R | Actual output width (or original width on `CMD=2`; `0` on error) |
| `0x003F02FC` | `MMIO_IMGDEC_OUT_H` | R | Actual output height (or original height on `CMD=2`; `0` on error) |
| `0x003F0300` | `MMIO_IMGDEC_STATUS` | R | `0` = Idle, `1` = OK, `2` = Error |
| `0x003F0304` | `MMIO_IMGDEC_CAPS` | R | Read-only capability magic: `0x494D4731` (`"IMG1"`) |

## 3. Host Implementation Notes (Win32 GDI+)
- Dynamically load `gdiplus.dll` (`GdiplusStartup`, `GdipCreateBitmapFromStream`, `GdipGetImageWidth/Height`, `GdipCreateBitmapFromScan0`, `GdipGetImageGraphicsContext`, `GdipSetInterpolationMode`, `GdipDrawImageRectI`, `GdipBitmapLockBits`, `GdipBitmapUnlockBits`, `GdipDisposeImage`).
- Validate `SRC_ADDR + SRC_LEN <= RAM_SIZE` and `SRC_LEN > 0 && SRC_LEN <= 16MB`.
- Create an `IStream` over the Guest RAM bytes (`CreateStreamOnHGlobal`), decode via `GdipCreateBitmapFromStream`.
- On `CMD == 2`: store original `(orig_w, orig_h)` into `OUT_W`/`OUT_H`, set `STATUS = 1`, release image.
- On `CMD == 1`: compute `(out_w, out_h)` (`MAX_W > 0 ? MAX_W : orig_w`, `MAX_H > 0 ? MAX_H : orig_h`, clamped to `<= 1920x1080`), validate `DST_ADDR + out_w * out_h * 4 <= RAM_SIZE`, render/scale into 32-bit `PixelFormat32bppARGB` buffer with high-quality bicubic interpolation, copy `0x00RRGGBB` pixels into Guest RAM at `DST_ADDR`, set `OUT_W`, `OUT_H`, `STATUS = 1`.

## 4. Verification Contract
- Guest test ROM: **`/home/test_hcr_007.rom`** (built from `/src/tests/test_hcr_007.z` + `meridian_net.z`).
- Checks:
  1. `r32(0x003F0304) == 0x494D4731` (`IMGDEC_CAPS`)
  2. Live HTTPS GET `https://httpbin.org/image/png` via `MERIDIAN` (`HCR-002`) retrieves valid PNG (`0x89 'P' 'N' 'G'`)
  3. `IMGDEC_CMD = 2` probes original `(W, H)` (`W > 0 && H > 0`, `STATUS == 1`)
  4. `IMGDEC_CMD = 1` with `MAX_W = 160, MAX_H = 120` decodes & scales into `0x00280000`, verifying `STATUS == 1`, `OUT_W == 160`, `OUT_H == 120`, and diverse non-zero RGB pixels
  5. Prints `HCR-007 IMGDEC PNG/JPEG HARDWARE DECODE PASS!` and exits `0`.
