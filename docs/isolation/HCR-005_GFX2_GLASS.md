# VM Hardware Change Request (HCR)

- **HCR ID**: HCR-005
- **Title**: Hardware 2D Anti-Aliased Rounded Rect & Real Frosted-Glass Blur DMA (`GFX2`)
- **Category**: [ ] New ISA Opcode  |  [x] New MMIO Device  |  [ ] VM Limit / Host Backend

## 1. Why Guest-Only Software Cannot Solve This
ZeroOS AURA 2.5 now renders a full-screen 1280x720 24-bit `NEBULA` galaxy wallpaper at 60 FPS. Performing real multi-pixel Gaussian/box blur (frosted glass) and sub-pixel anti-aliased rounded corners on 1280x720 regions in Guest software loops would consume tens of millions of CPU cycles per frame and drop Core 0 far below 60 FPS. A native C hardware-accelerated 2D DMA peripheral in `vm/zsvm.c` executes separable box blur and SDF anti-aliased rounded rectangles in < 0.2 ms per frame.

## 2. Proposed Hardware Interface
Assigned cleanly in FREE MMIO space (`0x003F0290 .. 0x003F02B4`, right after HCR-004 `0x003F0250..0x003F028C`):

- `0x003F0290` (`MMIO_GFX2_FB_ADDR`, **R/W**): Target 32-bit `0x00RRGGBB` framebuffer physical base address in Guest RAM (e.g., `BACKBUF_HD_ADDR = 0x01400000`).
- `0x003F0294` (`MMIO_GFX2_STRIDE`, **R/W**): Framebuffer row stride in pixels (e.g., `1280`).
- `0x003F0298` (`MMIO_GFX2_X`, **R/W**): Rectangle top-left X coordinate (pixels).
- `0x003F029C` (`MMIO_GFX2_Y`, **R/W**): Rectangle top-left Y coordinate (pixels).
- `0x003F02A0` (`MMIO_GFX2_W`, **R/W**): Rectangle width (pixels).
- `0x003F02A4` (`MMIO_GFX2_H`, **R/W**): Rectangle height (pixels).
- `0x003F02A8` (`MMIO_GFX2_RADIUS`, **R/W**): Corner radius (for Cmd 1/3) or blur radius `1..16` (for Cmd 2; rounded corner radius = `min(radius, 12)`).
- `0x003F02AC` (`MMIO_GFX2_COLOR`, **R/W**): `0xAARRGGBB` tint/fill color (`AA` = alpha `0..255`, `0` treated as opaque `255` for Cmd 1/3 if desired, or explicit `AA` where `255` = opaque; for Cmd 2 `AA` = glass tint opacity `0..255`).
- `0x003F02B0` (`MMIO_GFX2_CMD`, **W**): Trigger immediate synchronous DMA operation:
  - `1` = **Anti-Aliased Rounded Rect Fill**: SDF rounded box with smooth 1px edge alpha anti-aliasing, alpha-blended onto `FB_ADDR` with `GFX2_COLOR`.
  - `2` = **Real Frosted-Glass Blur Panel**: Performs separable 2-pass horizontal + vertical box blur (radius `r = clamp(RADIUS, 1, 12)`) directly on the existing pixels inside `[X..X+W, Y..Y+H]` of `FB_ADDR`, then alpha-blends the glass tint `GFX2_COLOR` over the blurred pixels (clipped to rounded corners of radius `min(r, 10)`).
  - `3` = **Anti-Aliased Rounded Rect Border**: 1px smooth anti-aliased rounded outline using `GFX2_COLOR`.
- `0x003F02B4` (`MMIO_GFX2_CAPS`, **R**): Read-only capability signature **`0x47465832`** (`"GFX2"`).

### Safety & Bounds Checking
- All pixel reads/writes are strictly bounds-checked against `RAM_SIZE` and clipped to `x >= 0`, `y >= 0`, `w > 0`, `h > 0`, `stride > 0`, `w <= 1920`, `h <= 1080`.
- Runs synchronously in host C on Core 0 in < 0.2 ms with zero dynamic allocation leaks (uses a static/heap scratch buffer sized to `w * h`).

## 3. Host C Implementation Contract (`vm/zsvm.c`)
```c
static uint32_t gfx2_fb = 0, gfx2_stride = 1280, gfx2_x = 0, gfx2_y = 0;
static uint32_t gfx2_w = 0, gfx2_h = 0, gfx2_radius = 6, gfx2_color = 0xC00C1A32;

// SDF helper for rounded rect: signed distance from rounded box edge
static inline float sdf_rrect(float px, float py, float hw, float hh, float r) {
    float qx = fabsf(px) - (hw - r);
    float qy = fabsf(py) - (hh - r);
    float ox = qx > 0.0f ? qx : 0.0f;
    float oy = qy > 0.0f ? qy : 0.0f;
    float m  = qx > qy ? qx : qy;
    return sqrtf(ox * ox + oy * oy) + (m < 0.0f ? m : 0.0f) - r;
}

// Cmd 1 (AA Rounded Fill): for each pixel in [x..x+w, y..y+h], cov = clamp(0.5f - sdf, 0, 1);
//   eff_a = (int)(alpha * cov); blend(dst, rgb, eff_a).
// Cmd 2 (Frosted-Glass Blur):
//   1) Horizontal box blur (radius r) into temp RGB buffer;
//   2) Vertical box blur (radius r) back into Guest RAM FB_ADDR, alpha-blending GFX2_COLOR
//      and applying rounded-corner SDF coverage mask!
// Cmd 3 (AA Rounded Border): cov = clamp(1.0f - fabsf(sdf + 0.5f), 0, 1); blend(dst, rgb, eff_a).
// MMIO_GFX2_CAPS (0x003F02B4) returns 0x47465832u.
```

## 4. Guest Verification Test
- Test path inside ZeroFS: `/src/tests/test_hcr_005.z` (pre-compiled binary: `/home/test_hcr_005.rom`)
- Expected PASS output: `HCR-005 GFX2 BLUR + AA ROUNDED RECT PASS!`
