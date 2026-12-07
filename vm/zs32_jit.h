/*
 * ZeroStack ZS-32 v14.0 Clean-Room x86-64 + SSE2 Basic-Block Dynamic JIT
 * (vm/zs32_jit.h) — Zero third-party libraries, 100% first-principles.
 *
 * Translates straight-line ZS-32 basic blocks (ALU, IEEE-754 FPU -> native
 * SSE2, TLB-accelerated loads/stores, branches & jumps) directly into native
 * x86-64 machine code in per-core lock-free RWX arenas.
 *
 * Calling Convention (Windows x64 ABI):
 *   int jit_block(Core *cpu [RCX], VM *vm [RDX]);
 *   Returns number of ZS-32 instructions completed in EAX, with cpu->pc updated.
 *   Callee-saved register bindings inside block:
 *     RBX = Core *cpu
 *     RBP = VM   *vm
 *     R12 = uint8_t  *ram
 *     R13 = uint8_t **tlb_r
 *     R14 = uint8_t **tlb_w
 *     R15 = uint32_t *regs (cpu->r)
 */

#ifndef ZS32_JIT_H
#define ZS32_JIT_H

#if defined(__x86_64__) || defined(_M_X64)
#define ZS32_HAS_JIT 1

#include <stddef.h>
#include <stdint.h>

#define JIT_SLOTS       4096u
#define JIT_ARENA_BYTES (2u * 1024u * 1024u)
#define JIT_MAX_INSTS   48

typedef int (*JitFn)(void *cpu, void *vm);

typedef struct {
    uint32_t tag_pa;
    uint32_t tag_mode; /* bit0 = is_user */
    uint32_t gen;
    int      inst_cnt;
    JitFn    fn;
} JitEntry;

typedef struct {
    uint8_t  *arena;
    uint32_t  used;
    uint32_t  gen;
    JitEntry  slots[JIT_SLOTS];
} CoreJit;

typedef struct {
    uint8_t *buf;
    uint32_t pos;
    uint32_t cap;
    int      oom;
} JitBuf;

static inline void jb1(JitBuf *b, uint8_t v) {
    if (b->pos < b->cap) b->buf[b->pos++] = v;
    else b->oom = 1;
}
static inline void jb2(JitBuf *b, uint8_t a, uint8_t c) { jb1(b, a); jb1(b, c); }
static inline void jb3(JitBuf *b, uint8_t a, uint8_t c, uint8_t d) { jb1(b, a); jb1(b, c); jb1(b, d); }
static inline void jb4(JitBuf *b, uint8_t a, uint8_t c, uint8_t d, uint8_t e) { jb1(b, a); jb1(b, c); jb1(b, d); jb1(b, e); }
static inline void jb32(JitBuf *b, uint32_t v) {
    jb1(b, (uint8_t)(v & 0xFFu));
    jb1(b, (uint8_t)((v >> 8) & 0xFFu));
    jb1(b, (uint8_t)((v >> 16) & 0xFFu));
    jb1(b, (uint8_t)((v >> 24) & 0xFFu));
}

/* mov eax, [r15 + reg*4] (or xor eax, eax if reg==0) */
static inline void emit_load_eax(JitBuf *b, uint32_t zreg) {
    if (zreg == 0u) {
        jb2(b, 0x31, 0xC0); /* xor eax, eax */
    } else {
        jb4(b, 0x41, 0x8B, 0x47, (uint8_t)(zreg << 2)); /* mov eax, [r15 + disp8] */
    }
}

/* mov ecx, [r15 + reg*4] (or xor ecx, ecx if reg==0) */
static inline void emit_load_ecx(JitBuf *b, uint32_t zreg) {
    if (zreg == 0u) {
        jb2(b, 0x31, 0xC9); /* xor ecx, ecx */
    } else {
        jb4(b, 0x41, 0x8B, 0x4F, (uint8_t)(zreg << 2)); /* mov ecx, [r15 + disp8] */
    }
}

/* mov [r15 + reg*4], eax (no-op if reg==0) */
static inline void emit_store_eax(JitBuf *b, uint32_t zreg) {
    if (zreg != 0u) {
        jb4(b, 0x41, 0x89, 0x47, (uint8_t)(zreg << 2)); /* mov [r15 + disp8], eax */
    }
}

/* Emit block return: cpu->pc = next_pc; return ret_cnt; */
static inline void emit_ret_const(JitBuf *b, uint32_t off_pc, uint32_t next_pc, int ret_cnt) {
    /* mov dword ptr [rbx + off_pc], next_pc */
    jb2(b, 0xC7, 0x83); jb32(b, off_pc); jb32(b, next_pc);
    /* mov eax, ret_cnt */
    jb1(b, 0xB8); jb32(b, (uint32_t)ret_cnt);
    /* pop r15..r12, rdi, rsi, rbp, rbx; ret */
    jb2(b, 0x41, 0x5F);
    jb2(b, 0x41, 0x5E);
    jb2(b, 0x41, 0x5D);
    jb2(b, 0x41, 0x5C);
    jb4(b, 0x5F, 0x5E, 0x5D, 0x5B);
    jb1(b, 0xC3);
}

/* Emit block return with dynamic next_pc in EAX: cpu->pc = eax; return ret_cnt; */
static inline void emit_ret_eax_pc(JitBuf *b, uint32_t off_pc, int ret_cnt) {
    /* mov [rbx + off_pc], eax */
    jb2(b, 0x89, 0x83); jb32(b, off_pc);
    /* mov eax, ret_cnt */
    jb1(b, 0xB8); jb32(b, (uint32_t)ret_cnt);
    jb2(b, 0x41, 0x5F);
    jb2(b, 0x41, 0x5E);
    jb2(b, 0x41, 0x5D);
    jb2(b, 0x41, 0x5C);
    jb4(b, 0x5F, 0x5E, 0x5D, 0x5B);
    jb1(b, 0xC3);
}

/* Patch a 32-bit rel jump placeholder at patch_pos to jump to current b->pos */
static inline void jb_patch_rel32(JitBuf *b, uint32_t patch_pos) {
    int32_t rel = (int32_t)b->pos - (int32_t)(patch_pos + 4u);
    b->buf[patch_pos + 0] = (uint8_t)(rel & 0xFF);
    b->buf[patch_pos + 1] = (uint8_t)((rel >> 8) & 0xFF);
    b->buf[patch_pos + 2] = (uint8_t)((rel >> 16) & 0xFF);
    b->buf[patch_pos + 3] = (uint8_t)((rel >> 24) & 0xFF);
}

static void jit_core_init(CoreJit *j) {
    memset(j, 0, sizeof(*j));
    j->arena = (uint8_t *)VirtualAlloc(NULL, JIT_ARENA_BYTES, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
}

static void jit_core_flush(CoreJit *j, uint32_t new_gen) {
    j->used = 0;
    j->gen = new_gen;
    for (uint32_t i = 0; i < JIT_SLOTS; i++) j->slots[i].fn = NULL;
}

/*
 * Compile a ZS-32 basic block starting at (start_va, start_pa) with is_user mode.
 * Returns pointer to cached JitEntry (or NULL if first instruction cannot be JITted).
 */
static JitEntry *jit_compile_block(
    CoreJit *cj, const uint8_t *ram, uint32_t ram_size,
    uint32_t start_va, uint32_t start_pa, uint32_t is_user, uint32_t gen,
    uint32_t off_pc, uint32_t off_regs, uint32_t off_tlb_r, uint32_t off_tlb_w, uint32_t off_ram
) {
    if (!cj->arena) return NULL;
    if (cj->used + 8192u > JIT_ARENA_BYTES) {
        jit_core_flush(cj, gen);
    }

    uint32_t slot = (start_pa >> 2) & (JIT_SLOTS - 1u);
    JitBuf jb;
    jb.buf = cj->arena + cj->used;
    jb.pos = 0;
    jb.cap = JIT_ARENA_BYTES - cj->used;
    jb.oom = 0;
    JitBuf *b = &jb;

    /* Prologue: save RBX, RBP, RSI, RDI, R12..R15 (8 regs = 16B stack aligned) */
    jb4(b, 0x53, 0x55, 0x56, 0x57);
    jb2(b, 0x41, 0x54);
    jb2(b, 0x41, 0x55);
    jb2(b, 0x41, 0x56);
    jb2(b, 0x41, 0x57);
    /* mov rbx, rcx (cpu); mov rbp, rdx (vm) */
    jb3(b, 0x48, 0x89, 0xCB);
    jb3(b, 0x48, 0x89, 0xD5);
    /* mov r12, [rbp + off_ram] */
    jb3(b, 0x4C, 0x8B, 0xA5); jb32(b, off_ram);
    /* lea r13, [rbx + off_tlb_r] */
    jb3(b, 0x4C, 0x8D, 0xAB); jb32(b, off_tlb_r);
    /* lea r14, [rbx + off_tlb_w] */
    jb3(b, 0x4C, 0x8D, 0xB3); jb32(b, off_tlb_w);
    /* lea r15, [rbx + off_regs] */
    jb3(b, 0x4C, 0x8D, 0xBB); jb32(b, off_regs);

    /* Bailout patches (at most 3 per inst) */
    uint32_t bail_jcc_pos[JIT_MAX_INSTS * 3];
    int      bail_inst_idx[JIT_MAX_INSTS * 3];
    int      bail_cnt = 0;

    uint32_t va = start_va;
    uint32_t pa = start_pa;
    uint32_t page_end_pa = (start_pa & ~0xFFFu) + 0x1000u;
    int count = 0;
    int terminated = 0;

    while (count < JIT_MAX_INSTS && pa + 4u <= page_end_pa && pa + 4u <= ram_size) {
        uint32_t inst = (uint32_t)ram[pa] | ((uint32_t)ram[pa + 1] << 8) |
                        ((uint32_t)ram[pa + 2] << 16) | ((uint32_t)ram[pa + 3] << 24);
        uint32_t op   = (inst >> 26) & 0x3Fu;
        uint32_t rd   = (inst >> 22) & 0x0Fu;
        uint32_t rs1  = (inst >> 18) & 0x0Fu;
        uint32_t rs2  = (inst >> 14) & 0x0Fu;
        uint32_t u14  = inst & 0x3FFFu;
        int32_t  s14  = (int32_t)(u14 << 18) >> 18;
        uint32_t next_va = va + 4u;

        switch (op) {
            /* --- R-Type ALU --- */
            case OP_ADD:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0x01, 0xC8); /* add eax, ecx */
                emit_store_eax(b, rd);
                break;
            case OP_SUB:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0x29, 0xC8); /* sub eax, ecx */
                emit_store_eax(b, rd);
                break;
            case OP_MUL:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb3(b, 0x0F, 0xAF, 0xC1); /* imul eax, ecx */
                emit_store_eax(b, rd);
                break;
            case OP_AND:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0x21, 0xC8);
                emit_store_eax(b, rd);
                break;
            case OP_OR:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0x09, 0xC8);
                emit_store_eax(b, rd);
                break;
            case OP_XOR:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0x31, 0xC8);
                emit_store_eax(b, rd);
                break;
            case OP_SHL:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0xD3, 0xE0); /* shl eax, cl (x86 masks cl & 31!) */
                emit_store_eax(b, rd);
                break;
            case OP_SHR:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0xD3, 0xE8); /* shr eax, cl */
                emit_store_eax(b, rd);
                break;
            case OP_SAR:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0xD3, 0xF8); /* sar eax, cl */
                emit_store_eax(b, rd);
                break;
            case OP_SLT:
            case OP_SLTU:
            case OP_SEQ:
            case OP_SNE:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0x39, 0xC8); /* cmp eax, ecx */
                if (op == OP_SLT)       jb3(b, 0x0F, 0x9C, 0xC0); /* setl al */
                else if (op == OP_SLTU) jb3(b, 0x0F, 0x92, 0xC0); /* setb al */
                else if (op == OP_SEQ)  jb3(b, 0x0F, 0x94, 0xC0); /* sete al */
                else                    jb3(b, 0x0F, 0x95, 0xC0); /* setne al */
                jb3(b, 0x0F, 0xB6, 0xC0); /* movzx eax, al */
                emit_store_eax(b, rd);
                break;

            /* --- I-Type ALU --- */
            case OP_ADDI:
                emit_load_eax(b, rs1);
                if (s14 != 0) { jb1(b, 0x05); jb32(b, (uint32_t)s14); } /* add eax, imm32 */
                emit_store_eax(b, rd);
                break;
            case OP_ANDI:
                emit_load_eax(b, rs1);
                jb1(b, 0x25); jb32(b, u14);
                emit_store_eax(b, rd);
                break;
            case OP_ORI:
                emit_load_eax(b, rs1);
                jb1(b, 0x0D); jb32(b, u14);
                emit_store_eax(b, rd);
                break;
            case OP_XORI:
                emit_load_eax(b, rs1);
                jb1(b, 0x35); jb32(b, u14);
                emit_store_eax(b, rd);
                break;
            case OP_SHLI:
                emit_load_eax(b, rs1);
                if (u14 & 31u) jb3(b, 0xC1, 0xE0, (uint8_t)(u14 & 31u));
                emit_store_eax(b, rd);
                break;
            case OP_SHRI:
                emit_load_eax(b, rs1);
                if (u14 & 31u) jb3(b, 0xC1, 0xE8, (uint8_t)(u14 & 31u));
                emit_store_eax(b, rd);
                break;
            case OP_SARI:
                emit_load_eax(b, rs1);
                if (u14 & 31u) jb3(b, 0xC1, 0xF8, (uint8_t)(u14 & 31u));
                emit_store_eax(b, rd);
                break;
            case OP_SLTI:
                emit_load_eax(b, rs1);
                jb1(b, 0x3D); jb32(b, (uint32_t)s14); /* cmp eax, s14 */
                jb3(b, 0x0F, 0x9C, 0xC0); /* setl al */
                jb3(b, 0x0F, 0xB6, 0xC0); /* movzx eax, al */
                emit_store_eax(b, rd);
                break;
            case OP_LUI:
                jb1(b, 0xB8); jb32(b, (inst & 0x3FFFFu) << 14);
                emit_store_eax(b, rd);
                break;

            /* --- Fast TLB / Direct RAM Loads (LDW, LDB, LDBU) --- */
            case OP_LDW:
            case OP_LDB:
            case OP_LDBU: {
                emit_load_eax(b, rs1);
                if (s14 != 0) { jb1(b, 0x05); jb32(b, (uint32_t)s14); }
                jb2(b, 0x89, 0xC6); /* mov esi, eax (zero-extended into rsi) */
                if (is_user) {
                    /* cmp esi, 0x00400000; jae bail */
                    jb2(b, 0x81, 0xFE); jb32(b, 0x00400000u);
                    jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    /* mov edi, esi; shr edi, 12; mov r8, [r13 + rdi*8]; test r8, r8; jz bail */
                    jb2(b, 0x89, 0xF7);
                    jb3(b, 0xC1, 0xEF, 12);
                    jb4(b, 0x4D, 0x8B, 0x44, 0xFD); jb1(b, 0x00); /* mov r8, [r13 + rdi*8 + 0] */
                    jb3(b, 0x4D, 0x85, 0xC0); /* test r8, r8 */
                    jb2(b, 0x0F, 0x84); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    /* and esi, 0xFFF */
                    jb2(b, 0x81, 0xE6); jb32(b, 0x00000FFFu);
                    if (op == OP_LDW) {
                        /* cmp esi, 0xFFD; jae bail (cross-page unaligned load) */
                        jb2(b, 0x81, 0xFE); jb32(b, 0x00000FFDu);
                        jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                        /* mov eax, [r8 + rsi] */
                        jb4(b, 0x41, 0x8B, 0x04, 0x30);
                    } else if (op == OP_LDB) {
                        /* movsx eax, byte ptr [r8 + rsi] */
                        jb4(b, 0x41, 0x0F, 0xBE, 0x04); jb1(b, 0x30);
                    } else {
                        /* movzx eax, byte ptr [r8 + rsi] */
                        jb4(b, 0x41, 0x0F, 0xB6, 0x04); jb1(b, 0x30);
                    }
                } else {
                    /* Kernel direct RAM fast path: bail if MMIO [0x3F0000..0x400000) or >= ram_size-4 */
                    jb2(b, 0x89, 0xF7); /* mov edi, esi */
                    jb2(b, 0x81, 0xEF); jb32(b, 0x003F0000u); /* sub edi, 0x3F0000 */
                    jb2(b, 0x81, 0xFF); jb32(b, 0x00010000u); /* cmp edi, 0x10000 */
                    jb2(b, 0x0F, 0x82); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    jb2(b, 0x81, 0xFE); jb32(b, ram_size - 4u);
                    jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    if (op == OP_LDW) {
                        /* mov eax, [r12 + rsi] */
                        jb4(b, 0x41, 0x8B, 0x04, 0x34);
                    } else if (op == OP_LDB) {
                        jb4(b, 0x41, 0x0F, 0xBE, 0x04); jb1(b, 0x34);
                    } else {
                        jb4(b, 0x41, 0x0F, 0xB6, 0x04); jb1(b, 0x34);
                    }
                }
                emit_store_eax(b, rd);
                break;
            }

            /* --- HCR-003: Native x86-64 SSE2 128-bit 4-wide SIMD (0x35..0x39) --- */
            case OP_VADD4:
            case OP_VSUB4:
            case OP_VMUL4:
            case OP_VDOT4:
            case OP_VSCALE4: {
                if (is_user) {
                    /* Bail cleanly to MMU-checked core_step for user mode */
                    jb1(b, 0xE9); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    break;
                }
                /* Kernel fast path: load rs1 -> esi, bounds check < ram_size-16 & not MMIO */
                emit_load_eax(b, rs1);
                jb2(b, 0x89, 0xC6); /* mov esi, eax */
                jb2(b, 0x81, 0xFE); jb32(b, ram_size - 16u);
                jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                /* movups xmm0, [r12 + rsi] */
                jb4(b, 0x41, 0x0F, 0x10, 0x04); jb1(b, 0x34);
                if (op == OP_VSCALE4) {
                    emit_load_eax(b, rs2);
                    jb4(b, 0x66, 0x0F, 0x6E, 0xC8); /* movd xmm1, eax */
                    jb4(b, 0x0F, 0xC6, 0xC9, 0x00); /* shufps xmm1, xmm1, 0x00 (broadcast) */
                    jb3(b, 0x0F, 0x59, 0xC1);       /* mulps xmm0, xmm1 */
                } else {
                    emit_load_eax(b, rs2);
                    jb2(b, 0x89, 0xC6); /* mov esi, eax */
                    jb2(b, 0x81, 0xFE); jb32(b, ram_size - 16u);
                    jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    /* movups xmm1, [r12 + rsi] */
                    jb4(b, 0x41, 0x0F, 0x10, 0x0C); jb1(b, 0x34);
                    if (op == OP_VADD4)      jb3(b, 0x0F, 0x58, 0xC1); /* addps xmm0, xmm1 */
                    else if (op == OP_VSUB4) jb3(b, 0x0F, 0x5C, 0xC1); /* subps xmm0, xmm1 */
                    else                     jb3(b, 0x0F, 0x59, 0xC1); /* mulps xmm0, xmm1 */
                }
                if (op == OP_VDOT4) {
                    /* Horizontal sum of xmm0 = [x0,x1,x2,x3] -> scalar float in eax */
                    jb3(b, 0x0F, 0x28, 0xC8);       /* movaps xmm1, xmm0 */
                    jb4(b, 0x0F, 0xC6, 0xC9, 0x4E); /* shufps xmm1, xmm1, 0x4E ([x2,x3,x0,x1]) */
                    jb3(b, 0x0F, 0x58, 0xC1);       /* addps xmm0, xmm1 */
                    jb3(b, 0x0F, 0x28, 0xC8);       /* movaps xmm1, xmm0 */
                    jb4(b, 0x0F, 0xC6, 0xC9, 0xB1); /* shufps xmm1, xmm1, 0xB1 ([x1,x0,x3,x2]) */
                    jb4(b, 0xF3, 0x0F, 0x58, 0xC1); /* addss xmm0, xmm1 */
                    jb4(b, 0x66, 0x0F, 0x7E, 0xC0); /* movd eax, xmm0 */
                    emit_store_eax(b, rd);
                } else {
                    emit_load_eax(b, rd);
                    jb2(b, 0x89, 0xC6); /* mov esi, eax */
                    jb2(b, 0x81, 0xFE); jb32(b, ram_size - 16u);
                    jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    /* movups [r12 + rsi], xmm0 */
                    jb4(b, 0x41, 0x0F, 0x11, 0x04); jb1(b, 0x34);
                }
                break;
            }

            /* --- Fast TLB / Direct RAM Stores (STW, STB) --- */
            case OP_STW:
            case OP_STB: {
                emit_load_eax(b, rs1);
                if (s14 != 0) { jb1(b, 0x05); jb32(b, (uint32_t)s14); }
                jb2(b, 0x89, 0xC6); /* mov esi, eax */
                emit_load_ecx(b, rd); /* value in ecx */
                if (is_user) {
                    jb2(b, 0x81, 0xFE); jb32(b, 0x00400000u);
                    jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    jb2(b, 0x89, 0xF7);
                    jb3(b, 0xC1, 0xEF, 12);
                    /* mov r8, [r14 + rdi*8] (writable TLB!) */
                    jb4(b, 0x4D, 0x8B, 0x44, 0xFE); jb1(b, 0x00);
                    jb3(b, 0x4D, 0x85, 0xC0);
                    jb2(b, 0x0F, 0x84); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    jb2(b, 0x81, 0xE6); jb32(b, 0x00000FFFu);
                    if (op == OP_STW) {
                        jb2(b, 0x81, 0xFE); jb32(b, 0x00000FFDu);
                        jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                        /* mov [r8 + rsi], ecx */
                        jb4(b, 0x41, 0x89, 0x0C, 0x30);
                    } else {
                        /* mov [r8 + rsi], cl */
                        jb4(b, 0x41, 0x88, 0x0C, 0x30);
                    }
                } else {
                    /* Kernel store: bail on MMIO [0x3F0000..0x400000), PageTable [0x190000..0x1B0000), or >= ram_size-4 */
                    jb2(b, 0x89, 0xF7);
                    jb2(b, 0x81, 0xEF); jb32(b, 0x003F0000u);
                    jb2(b, 0x81, 0xFF); jb32(b, 0x00010000u);
                    jb2(b, 0x0F, 0x82); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    jb2(b, 0x89, 0xF7);
                    jb2(b, 0x81, 0xEF); jb32(b, 0x00190000u);
                    jb2(b, 0x81, 0xFF); jb32(b, 0x00020000u); /* 0x190000..0x1B0000 (Page Tables only!) */
                    jb2(b, 0x0F, 0x82); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    jb2(b, 0x81, 0xFE); jb32(b, ram_size - 4u);
                    jb2(b, 0x0F, 0x83); bail_jcc_pos[bail_cnt] = b->pos; bail_inst_idx[bail_cnt++] = count; jb32(b, 0);
                    if (op == OP_STW) {
                        jb4(b, 0x41, 0x89, 0x0C, 0x34); /* mov [r12 + rsi], ecx */
                    } else {
                        jb4(b, 0x41, 0x88, 0x0C, 0x34); /* mov [r12 + rsi], cl */
                    }
                }
                break;
            }

            /* --- Native Hardware x86-64 SSE2 IEEE-754 FPU (0x2D..0x34) --- */
            case OP_FADD:
            case OP_FSUB:
            case OP_FMUL:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb4(b, 0x66, 0x0F, 0x6E, 0xC0); /* movd xmm0, eax */
                jb4(b, 0x66, 0x0F, 0x6E, 0xC9); /* movd xmm1, ecx */
                if (op == OP_FADD)      jb4(b, 0xF3, 0x0F, 0x58, 0xC1); /* addss xmm0, xmm1 */
                else if (op == OP_FSUB) jb4(b, 0xF3, 0x0F, 0x5C, 0xC1); /* subss xmm0, xmm1 */
                else                    jb4(b, 0xF3, 0x0F, 0x59, 0xC1); /* mulss xmm0, xmm1 */
                jb4(b, 0x66, 0x0F, 0x7E, 0xC0); /* movd eax, xmm0 */
                emit_store_eax(b, rd);
                break;
            case OP_FDIV:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb2(b, 0xF7, 0xC1); jb32(b, 0x7FFFFFFFu);
                jb2(b, 0x75, 0x04); /* jnz do_div */
                jb2(b, 0x31, 0xC0); /* xor eax, eax */
                jb2(b, 0xEB, 0x10); /* jmp done (16 bytes) */
                jb4(b, 0x66, 0x0F, 0x6E, 0xC0);
                jb4(b, 0x66, 0x0F, 0x6E, 0xC9);
                jb4(b, 0xF3, 0x0F, 0x5E, 0xC1); /* divss xmm0, xmm1 */
                jb4(b, 0x66, 0x0F, 0x7E, 0xC0);
                emit_store_eax(b, rd);
                break;
            case OP_FSQRT:
                emit_load_eax(b, rs1);
                jb2(b, 0x85, 0xC0);
                jb2(b, 0x7F, 0x04); /* jg do_sqrt */
                jb2(b, 0x31, 0xC0);
                jb2(b, 0xEB, 0x0C); /* jmp done (12 bytes) */
                jb4(b, 0x66, 0x0F, 0x6E, 0xC0);
                jb4(b, 0xF3, 0x0F, 0x51, 0xC0); /* sqrtss xmm0, xmm0 */
                jb4(b, 0x66, 0x0F, 0x7E, 0xC0);
                emit_store_eax(b, rd);
                break;
            case OP_ITOF:
                emit_load_eax(b, rs1);
                jb4(b, 0xF3, 0x0F, 0x2A, 0xC0); /* cvtsi2ss xmm0, eax */
                jb4(b, 0x66, 0x0F, 0x7E, 0xC0);
                emit_store_eax(b, rd);
                break;
            case OP_FTOI:
                emit_load_eax(b, rs1);
                jb4(b, 0x66, 0x0F, 0x6E, 0xC0);
                jb4(b, 0xF3, 0x0F, 0x2C, 0xC0); /* cvttss2si eax, xmm0 */
                emit_store_eax(b, rd);
                break;
            case OP_FLT:
                emit_load_eax(b, rs1); emit_load_ecx(b, rs2);
                jb4(b, 0x66, 0x0F, 0x6E, 0xC0); /* movd xmm0, eax */
                jb4(b, 0x66, 0x0F, 0x6E, 0xC9); /* movd xmm1, ecx */
                jb2(b, 0x31, 0xC0);             /* xor eax, eax */
                jb3(b, 0x0F, 0x2E, 0xC8);       /* ucomiss xmm1, xmm0 (xmm1 > xmm0 => CF=0,ZF=0,PF=0) */
                jb3(b, 0x0F, 0x97, 0xC0);       /* seta al */
                emit_store_eax(b, rd);
                break;

            /* --- Conditional Branches (Terminate Block) --- */
            case OP_BEQ:
            case OP_BNE:
            case OP_BLT:
            case OP_BGE:
            case OP_BLTU:
            case OP_BGEU: {
                uint32_t target_va = (uint32_t)((int32_t)va + (s14 << 2));
                emit_load_eax(b, rd); emit_load_ecx(b, rs1);
                jb2(b, 0x39, 0xC8); /* cmp eax, ecx */
                /* mov eax, next_va; mov edx, target_va; cmovcc eax, edx */
                jb1(b, 0xB8); jb32(b, next_va);
                jb1(b, 0xBA); jb32(b, target_va);
                if (op == OP_BEQ)       jb3(b, 0x0F, 0x44, 0xC2); /* cmove  eax, edx */
                else if (op == OP_BNE)  jb3(b, 0x0F, 0x45, 0xC2); /* cmovne eax, edx */
                else if (op == OP_BLT)  jb3(b, 0x0F, 0x4C, 0xC2); /* cmovl  eax, edx */
                else if (op == OP_BGE)  jb3(b, 0x0F, 0x4D, 0xC2); /* cmovge eax, edx */
                else if (op == OP_BLTU) jb3(b, 0x0F, 0x42, 0xC2); /* cmovb  eax, edx */
                else                    jb3(b, 0x0F, 0x43, 0xC2); /* cmovae eax, edx */
                count++;
                emit_ret_eax_pc(b, off_pc, count);
                terminated = 1;
                break;
            }

            /* --- Unconditional Jumps (Terminate Block) --- */
            case OP_JAL: {
                int32_t s22 = (int32_t)((inst & 0x3FFFFFu) << 10) >> 10;
                uint32_t target_va = (uint32_t)((int32_t)va + (s22 << 2));
                if (rd != 0u) {
                    jb1(b, 0xB8); jb32(b, next_va);
                    emit_store_eax(b, rd);
                }
                count++;
                emit_ret_const(b, off_pc, target_va, count);
                terminated = 1;
                break;
            }
            case OP_JALR: {
                emit_load_eax(b, rs1);
                if (s14 != 0) { jb1(b, 0x05); jb32(b, (uint32_t)s14); }
                jb1(b, 0x25); jb32(b, ~3u); /* and eax, ~3 */
                if (rd != 0u) {
                    jb1(b, 0xB9); jb32(b, next_va);
                    jb4(b, 0x41, 0x89, 0x4F, (uint8_t)(rd << 2)); /* mov [r15 + rd*4], ecx */
                }
                count++;
                emit_ret_eax_pc(b, off_pc, count);
                terminated = 1;
                break;
            }

            default:
                /* Unsupported / complex opcode (DIV, MOD, ECALL, ERET, HALT, LDH/STH): stop block before it */
                goto end_block;
        }

        if (terminated) break;
        count++;
        va = next_va;
        pa += 4u;
    }

end_block:
    if (count == 0 || b->oom) return NULL;
    if (!terminated) {
        emit_ret_const(b, off_pc, va, count);
    }

    /* Emit cold bailout stubs at end of block */
    for (int bi = 0; bi < bail_cnt; bi++) {
        jb_patch_rel32(b, bail_jcc_pos[bi]);
        int k = bail_inst_idx[bi];
        emit_ret_const(b, off_pc, start_va + (uint32_t)(k << 2), k);
    }
    if (b->oom) return NULL;

    /* Align next allocation to 16 bytes */
    uint32_t sz = (b->pos + 15u) & ~15u;
    JitEntry *ent = &cj->slots[slot];
    ent->tag_pa   = start_pa;
    ent->tag_mode = is_user;
    ent->gen      = gen;
    ent->inst_cnt = count;
    ent->fn       = (JitFn)(void *)jb.buf;
    cj->used     += sz;
    return ent;
}

#else
#define ZS32_HAS_JIT 0
#endif

#endif /* ZS32_JIT_H */
