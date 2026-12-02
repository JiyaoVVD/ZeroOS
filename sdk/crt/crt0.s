; =============================================================================
; ZeroStack Runtime Startup & Fast Block Primitives (05_sdk/crt0.s)
; Calling convention (matches zsc.s):
;   Args pushed left-to-right on stack.
;   With prologue (PUSH LR; PUSH FP; MOV FP, SP):
;     3-arg fn(a, b, c): a=[FP+16], b=[FP+12], c=[FP+8]
; =============================================================================
_start:
    CALL _F_main
    LI   R2, 0x003F0050     ; MMIO_EXIT
    STW  R1, R2, 0
    HALT

; fast_memset32(dst, val, count)
_F_fast_memset32:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16         ; dst
    LDW  R2, FP, 12         ; val
    LDW  R3, FP, 8          ; count
    LI   R4, 4
fm_unroll:
    BLT  R3, R4, fm_tail
    STW  R2, R1, 0
    STW  R2, R1, 4
    STW  R2, R1, 8
    STW  R2, R1, 12
    ADDI R1, R1, 16
    ADDI R3, R3, -4
    JMP  fm_unroll
fm_tail:
    BEQ  R3, R0, fm_done
    STW  R2, R1, 0
    ADDI R1, R1, 4
    ADDI R3, R3, -1
    JMP  fm_tail
fm_done:
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; fast_memcpy32(dst, src, count)
_F_fast_memcpy32:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R1, FP, 16         ; dst
    LDW  R2, FP, 12         ; src
    LDW  R3, FP, 8          ; count
    LI   R4, 4
fc_unroll:
    BLT  R3, R4, fc_tail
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
    JMP  fc_unroll
fc_tail:
    BEQ  R3, R0, fc_done
    LDW  R5, R2, 0
    STW  R5, R1, 0
    ADDI R1, R1, 4
    ADDI R2, R2, 4
    ADDI R3, R3, -1
    JMP  fc_tail
fc_done:
    MOV  SP, FP
    POP  FP
    POP  LR
    RET
