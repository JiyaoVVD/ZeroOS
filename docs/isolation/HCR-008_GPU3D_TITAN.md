# Hardware Change Request: HCR-008
**Title**: Hardware 3D GPU Batch Triangle Rasterizer + 32-bit Z-Buffer (`GPU3D` / `TITAN`)
**Requester**: Isolated ZeroOS Autonomous Agent (Release 17 — `TITAN 3D Studio`)
**Target MMIO Range**: `0x003F0308 .. 0x003F0330` (11 × 32-bit registers, currently unassigned in `/docs/VM_MMIO_MAP.md`)

## 1. Motivation & Software Limitation
ZeroOS 26.0 has 128-bit SIMD raytracing (`PRISM`) and 2D glass/font DMA (`GFX2`, `GLYPH`, `IMGDEC`), but lacks a real-time 3D polygon rasterization pipeline with per-pixel depth testing (Z-Buffer). Performing barycentric Gouraud color interpolation + 32-bit depth comparisons for hundreds of triangles per frame in guest ZLang would exceed per-frame budgets. A single batch-DMA `GPU3D` MMIO peripheral enables real-time 60 FPS 3D shaded mesh rendering with exact Z-buffer occlusion directly into Guest RAM.

## 2. MMIO Register Specification (`0x003F0308 .. 0x003F0330`)

| Address | Name | Access | Description |
| :--- | :--- | :---: | :--- |
| `0x003F0308` | `MMIO_GPU3D_FB` | R/W | Target 32-bit (`0x00RRGGBB`) framebuffer physical base address in Guest RAM |
| `0x003F030C` | `MMIO_GPU3D_ZBUF` | R/W | 32-bit unsigned Z-Buffer physical base address in Guest RAM (`W * H * 4` bytes) |
| `0x003F0310` | `MMIO_GPU3D_W` | R/W | Viewport width in pixels (clamped `1..1280`) |
| `0x003F0314` | `MMIO_GPU3D_H` | R/W | Viewport height in pixels (clamped `1..720`) |
| `0x003F0318` | `MMIO_GPU3D_STRIDE` | R/W | Framebuffer row stride in pixels (if `0`, defaults to `W`) |
| `0x003F031C` | `MMIO_GPU3D_CLEAR_COL` | R/W | `0x00RRGGBB` clear color for `CMD = 1` |
| `0x003F0320` | `MMIO_GPU3D_VBUF` | R/W | Guest RAM physical address of triangle batch buffer (36 bytes = 9 × `uint32_t` per triangle) |
| `0x003F0324` | `MMIO_GPU3D_TRI_CNT` | R/W | Number of triangles in batch (clamped `0..8192`) |
| `0x003F0328` | `MMIO_GPU3D_CMD` | W | `1`: Clear `FB` (`CLEAR_COL`) & `ZBUF` (`0xFFFFFFFF`); `2`: Rasterize `TRI_CNT` Gouraud-shaded Z-buffered triangles; `3`: Draw `TRI_CNT` triangle wireframes (using `v0.col`) |
| `0x003F032C` | `MMIO_GPU3D_PIX_OUT` | R | Total pixels written (passing Z-test) by the last `CMD = 2` or `3` |
| `0x003F0330` | `MMIO_GPU3D_CAPS` | R | Read-only capability magic: `0x54495433` (`"TIT3"`) |

## 3. Triangle Vertex Batch Format (36 Bytes per Triangle)
Each triangle `i` at `VBUF + i * 36` consists of 3 vertices (`v0`, `v1`, `v2`), each 3 × `uint32_t`:
- `word +0`: `xy = ((uint32_t)(int16_t)y << 16) | ((uint16_t)(int16_t)x)` (signed 16-bit screen coordinates)
- `word +1`: `z` = 32-bit unsigned depth (smaller `z` is closer to camera; `0xFFFFFFFF` is farthest)
- `word +2`: `col` = `0x00RRGGBB` vertex RGB color

## 4. Host Implementation Notes
- **CMD 1 (Clear)**: Validate `FB` and `ZBUF` ranges `< RAM_SIZE`; fill `W×H` pixels in `FB` (stride `STRIDE`) with `CLEAR_COL` and fill `W×H` entries in `ZBUF` (tight stride `W`) with `0xFFFFFFFF`.
- **CMD 2 (Gouraud + Z-Buffer Rasterize)**:
  - For each triangle, unpack signed 16-bit `(x0,y0),(x1,y1),(x2,y2)`, `z0,z1,z2`, and RGB `(r0,g0,b0)...`.
  - Compute signed 2D edge area `area = (x1 - x0)*(y2 - y0) - (y1 - y0)*(x2 - x0)`. Skip degenerate `area == 0`; accept both windings (if `area < 0`, negate weights or swap v1/v2).
  - Clamp bounding box to `[0..W-1] × [0..H-1]`. For each pixel `(px, py)` inside triangle (barycentric weights `w0, w1, w2 >= 0`):
    - Interpolate `z = (uint32_t)(w0*z0 + w1*z1 + w2*z2)`.
    - If `z < zbuf[py * W + px]`: write `zbuf[py * W + px] = z`, interpolate `(r, g, b)` clamped `0..255`, write `fb[py * stride + px] = (r<<16)|(g<<8)|b`, increment `pix_out`.
- **CMD 3 (Wireframe Overlay)**: Draw 3 triangle edges via Bresenham lines using `v0.col` into `FB` (clamped to viewport), incrementing `pix_out`.

## 5. Verification Contract
- Guest test ROM: **`/home/test_hcr_008.rom`** (built from `/src/tests/test_hcr_008.z`).
- Checks:
  1. `r32(0x003F0330) == 0x54495433` (`GPU3D_CAPS`)
  2. `CMD = 1` clears FB (`0x00081020`) and ZBuf (`0xFFFFFFFF`)
  3. `CMD = 2` submits **NEAR Cyan triangle (`z=500`) FIRST**, then **FAR Red triangle (`z=2000`) SECOND** overlapping at center `(160, 100)`; asserts center pixel stays Cyan (`B > 180 && R < 40`) and `Z(160,100) < 1000` (proving true hardware Z-Buffer occlusion!)
  4. `CMD = 3` wireframe draws `PIX_OUT > 50`
  5. Prints `HCR-008 GPU3D GOURAUD + Z-BUFFER PASS!` and exits `0`.
