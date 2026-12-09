; =============================================================================
; ZeroOS 3.0 User App Startup & ECALL Syscall Bridge (sdk/crt/app_crt0.s)
; Linked at Virtual 0x00080000.
; Works BOTH as:
;   - MMU-isolated User-Mode windowed process (entered via ERET with LR == 0 -> SYS_EXIT on return)
;   - Legacy fullscreen app (entered via JALR with LR != 0 -> RET on return)
; =============================================================================
.org 0x00080000

_app_start:
    PUSH LR
    CALL _F_main
    POP  LR
    BEQ  LR, R0, _app_do_exit
    RET

_app_do_exit:
    MOV  R2, R1             ; exit code in a1 (R2)
    LI   R1, 0              ; SYS_EXIT = 0
    ECALL
_app_hang:
    JMP  _app_hang

; os_syscall(num, a1, a2, a3, a4) -> hardware ECALL into ZeroOS Kernel!
_F_os_syscall:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 24
    LDW  R2, FP, 20
    LDW  R3, FP, 16
    LDW  R4, FP, 12
    LDW  R5, FP, 8
    ECALL
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; fast_memset32(dst, val, count)
_F_fast_memset32:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    LI   R4, 4
afm_u:
    BLT  R3, R4, afm_t
    STW  R2, R1, 0
    STW  R2, R1, 4
    STW  R2, R1, 8
    STW  R2, R1, 12
    ADDI R1, R1, 16
    ADDI R3, R3, -4
    JMP  afm_u
afm_t:
    BEQ  R3, R0, afm_d
    STW  R2, R1, 0
    ADDI R1, R1, 4
    ADDI R3, R3, -1
    JMP  afm_t
afm_d:
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; fast_memcpy32(dst, src, count)
_F_fast_memcpy32:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    LI   R4, 4
afc_u:
    BLT  R3, R4, afc_t
    LDW  R5, R2, 0
    STW  R5, R1, 0
    LDW  R5, R2, 4
    STW  R5, R1, 4
    LDW  R5, R2, 8
    STW  R5, R1, 8
    LDW  R5, R2, 12
    STW  R5, R1, 12
    ADDI R1, R1, 16
    ADDI R2, R2, 16
    ADDI R3, R3, -4
    JMP  afc_u
afc_t:
    BEQ  R3, R0, afc_d
    LDW  R5, R2, 0
    STW  R5, R1, 0
    ADDI R1, R1, 4
    ADDI R2, R2, 4
    ADDI R3, R3, -1
    JMP  afc_t
afc_d:
    MOV  SP, FP
    POP  FP
    POP  LR
    RET
; HCR-003 128-bit SIMD VDOT4 intrinsic for Ring3 User Apps (Release 40)
_F_simd_vdot4:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R2, FP, 12
    LDW  R3, FP, 8
    MOV  R1, R0
    .word 0xE048C000
    MOV  SP, FP
    POP  FP
    POP  LR
    RET
