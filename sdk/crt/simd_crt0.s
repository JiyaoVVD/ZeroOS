; =============================================================================
; simd_crt0.s - Startup + HCR-003 128-bit SIMD Intrinsic Trampolines
; Encodes R-type opcodes 0x35..0x39 directly via .word for universal assembly:
;   VADD4   R1, R2, R3 = 0xD448C000
;   VSUB4   R1, R2, R3 = 0xD848C000
;   VMUL4   R1, R2, R3 = 0xDC48C000
;   VDOT4   R1, R2, R3 = 0xE048C000
;   VSCALE4 R1, R2, R3 = 0xE448C000
; =============================================================================
_start:
    CALL _F_main
    LI   R2, 0x003F0050     ; MMIO_EXIT
    STW  R1, R2, 0
    HALT

; simd_vadd4(dst, a, b)
_F_simd_vadd4:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    .word 0xD448C000        ; VADD4 R1, R2, R3
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; simd_vsub4(dst, a, b)
_F_simd_vsub4:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    .word 0xD848C000        ; VSUB4 R1, R2, R3
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; simd_vmul4(dst, a, b)
_F_simd_vmul4:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    .word 0xDC48C000        ; VMUL4 R1, R2, R3
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; simd_vdot4(a, b) -> R1 (float bits)
_F_simd_vdot4:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    MOV  R1, R0
    .word 0xE048C000        ; VDOT4 R1, R2, R3
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; simd_vscale4(dst, a, scale_f)
_F_simd_vscale4:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    .word 0xE448C000        ; VSCALE4 R1, R2, R3
    MOV  SP, FP
    POP  FP
    POP  LR
    RET
