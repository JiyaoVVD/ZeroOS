# VM Hardware Change Request (HCR)

- **HCR ID**: HCR-003
- **Title**: 128-bit 4-Wide IEEE-754 SIMD Vector ISA Extensions (`0x35..0x39`) + SSE2 JIT
- **Category**: [x] New ISA Opcode  |  [ ] New MMIO Device  |  [ ] VM Limit / Host Backend

## 1. Why Guest-Only Software Cannot Solve This
ZS-32 v14.0 currently decodes 53 instructions (`0x00..0x34`), including scalar IEEE-754 FPU ops (`0x2D..0x34`), leaving opcodes `0x35..0x39` (53..57) unassigned. Guest software cannot invent or execute CPU instructions not decoded by `vm/zsvm.c` or compiled by the x86-64+SSE2 JIT (`vm/zs32_jit.h`). Adding 4-wide 128-bit packed single-precision SIMD instructions unlocks single-instruction 4-component vector math (`vec4` / `mat4` / lighting / physics) with native x86-64 SSE2 `MOVUPS`/`ADDPS`/`SUBPS`/`MULPS` acceleration.

## 2. Proposed Hardware Interface
Standard ZS-32 **R-type** 32-bit encoding: `(opc << 26) | (rd << 22) | (rs1 << 18) | (rs2 << 14)`

| Opcode | Mnemonic | Semantics (4-wide `float[4]`, 16-byte vector in Guest RAM) |
|--------|----------|------------------------------------------------------------|
| `0x35` (53) | `VADD4 rd, rs1, rs2` | `dst[0..3] = a[0..3] + b[0..3]` where `dst=reg[rd]`, `a=reg[rs1]`, `b=reg[rs2]` |
| `0x36` (54) | `VSUB4 rd, rs1, rs2` | `dst[0..3] = a[0..3] - b[0..3]` where `dst=reg[rd]`, `a=reg[rs1]`, `b=reg[rs2]` |
| `0x37` (55) | `VMUL4 rd, rs1, rs2` | `dst[0..3] = a[0..3] * b[0..3]` where `dst=reg[rd]`, `a=reg[rs1]`, `b=reg[rs2]` |
| `0x38` (56) | `VDOT4 rd, rs1, rs2` | `reg[rd] = float_bits(a[0]*b[0] + a[1]*b[1] + a[2]*b[2] + a[3]*b[3])` (`rs1`/`rs2` are pointers; `rd` receives scalar IEEE-754 float bits; `rd == 0` ignored) |
| `0x39` (57) | `VSCALE4 rd, rs1, rs2` | `dst[0..3] = a[0..3] * float_from_bits(reg[rs2])` where `dst=reg[rd]`, `a=reg[rs1]`, scalar `s=reg[rs2]` |

### Memory Safety, MMU/W^X & Thread-Safety
- All pointer operands (`dst`, `a`, `b`) are 32-bit Guest addresses translated via the CPU's active MMU (`mmu_translate` for read on `a`/`b`, write on `dst` across all 4 words `[0, 4, 8, 12]`, or fast-path flat RAM check when `mmu_en == 0`).
- Unaligned-safe (`memcpy` / SSE2 `MOVUPS`), safe for overlapping `dst == a` or `dst == b` (read inputs into local `float[4]` / `XMM0`/`XMM1` before storing `dst`).
- Fully re-entrant across all 16 SMP cores (uses only per-core registers and memory).

## 3. Host C Implementation Contract (`vm/zsvm.c` & `vm/zs32_jit.h`)
```c
// Interpreter helper in vm/zsvm.c:
static inline float u32_to_f32(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static inline uint32_t f32_to_u32(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }

// Inside CPU step switch (opc):
case 0x35: // VADD4 rd, rs1, rs2
case 0x36: // VSUB4 rd, rs1, rs2
case 0x37: // VMUL4 rd, rs1, rs2
{
    uint32_t pa = r[rs1], pb = r[rs2], pd = r[rd];
    float va[4], vb[4], vo[4];
    for (int k = 0; k < 4; k++) {
        va[k] = u32_to_f32(mem_read32(cpu, pa + k * 4));
        vb[k] = u32_to_f32(mem_read32(cpu, pb + k * 4));
    }
    for (int k = 0; k < 4; k++) {
        if (opc == 0x35) vo[k] = va[k] + vb[k];
        else if (opc == 0x36) vo[k] = va[k] - vb[k];
        else vo[k] = va[k] * vb[k];
    }
    for (int k = 0; k < 4; k++) mem_write32(cpu, pd + k * 4, f32_to_u32(vo[k]));
    break;
}
case 0x38: // VDOT4 rd, rs1, rs2
{
    uint32_t pa = r[rs1], pb = r[rs2];
    float sum = 0.0f;
    for (int k = 0; k < 4; k++)
        sum += u32_to_f32(mem_read32(cpu, pa + k * 4)) * u32_to_f32(mem_read32(cpu, pb + k * 4));
    if (rd != 0) r[rd] = f32_to_u32(sum);
    break;
}
case 0x39: // VSCALE4 rd, rs1, rs2
{
    uint32_t pa = r[rs1], pd = r[rd];
    float s = u32_to_f32(r[rs2]), va[4];
    for (int k = 0; k < 4; k++) va[k] = u32_to_f32(mem_read32(cpu, pa + k * 4)) * s;
    for (int k = 0; k < 4; k++) mem_write32(cpu, pd + k * 4, f32_to_u32(va[k]));
    break;
}

// x86-64 SSE2 JIT fast-path in vm/zs32_jit.h (when mmu_en == 0 & bounds-checked):
//   MOVUPS xmm0, [ram_base + rs1]
//   MOVUPS xmm1, [ram_base + rs2]
//   ADDPS / SUBPS / MULPS xmm0, xmm1
//   MOVUPS [ram_base + rd], xmm0
//   (VDOT4: MULPS xmm0, xmm1; MOVHLPS/SHUFPS horizontal sum -> MOVD r[rd], xmm0)
//   (VSCALE4: MOVD xmm1, r[rs2]; SHUFPS xmm1, xmm1, 0x00; MULPS xmm0, xmm1; MOVUPS [rd], xmm0)
```

## 4. Guest Verification Test
- Test path inside ZeroFS: `/src/tests/test_hcr_003.z` + `/src/crt/simd_crt0.s` (pre-compiled binary: `/home/test_hcr_003.rom`)
- Expected PASS output: `HCR-003 128-BIT SIMD ISA TEST PASS!`
