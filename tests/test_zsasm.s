; Comprehensive smoke test for Stage-2 zsasm.bin!
.equ SER_OUT  0x003F0024
.equ VRAM     0x00380000

    LI   R10, SER_OUT
    LA   R1, msg
    CALL print_str

    ; Test stack PUSH/POP + arithmetic (7 * 6 = 42 = '*')
    LI   R1, 7
    PUSH R1
    LI   R2, 6
    POP  R1
    MUL  R1, R1, R2
    STW  R1, R10, 0      ; prints '*'
    LI   R1, '\n'
    STW  R1, R10, 0

    ; Draw a quick 320x200 RGB gradient directly to VRAM to prove graphics work!
    LI   R4, VRAM
    LI   R5, 0           ; y = 0
y_loop:
    LI   R6, 200
    BGE  R5, R6, done_gfx
    LI   R7, 0           ; x = 0
x_loop:
    LI   R6, 320
    BGE  R7, R6, next_y
    ; color = ((x * 255 / 320) << 16) | ((y * 255 / 200) << 8) | 0x80
    SHLI R1, R7, 15      ; red-ish
    ANDI R2, R5, 0xFF
    SHLI R2, R2, 8       ; green
    OR   R1, R1, R2
    ORI  R1, R1, 0x90    ; blue
    STW  R1, R4, 0
    ADDI R4, R4, 4
    ADDI R7, R7, 1
    JMP  x_loop
next_y:
    ADDI R5, R5, 1
    JMP  y_loop

done_gfx:
    HALT

print_str:
    PUSH LR
ps_loop:
    LDBU R2, R1, 0
    BEQ  R2, R0, ps_done
    STW  R2, R10, 0
    ADDI R1, R1, 1
    JMP  ps_loop
ps_done:
    POP  LR
    RET

msg:
    .strz "ZSASM OK "
    .algn
