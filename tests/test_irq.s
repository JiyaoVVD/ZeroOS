; Hardware Preemptive Timer IRQ + ERET Unit Test (07_os/test_irq.s)
; Runs two infinite-loop counter tasks (Task A & Task B) sharing ZERO yield calls.
; Hardware Timer IRQ fires every 200 cycles, saves ALL registers + EPC, switches
; between Task A and Task B, and stops after 10 interrupts to verify BOTH tasks
; made real preemptive progress!
.equ MMIO_SER_OUT    0x003F0024
.equ MMIO_EPC        0x003F0058
.equ MMIO_IRQ_VEC    0x003F005C
.equ MMIO_IRQ_EN     0x003F0068
.equ MMIO_IRQ_PERIOD 0x003F006C

    JMP  _start
    .word 0             ; 0x04: save_r1
    .word 0             ; 0x08: save_r2
    .word 0             ; 0x0C: cur_pcb

_start:
    ; Init Task A PCB (pcb_a)
    LA   R1, pcb_a
    LA   R2, task_a
    STW  R2, R1, 64     ; pc = task_a
    LI   R2, 0x00308000
    STW  R2, R1, 56     ; sp

    ; Init Task B PCB (pcb_b)
    LA   R1, pcb_b
    LA   R2, task_b
    STW  R2, R1, 64     ; pc = task_b
    LI   R2, 0x00310000
    STW  R2, R1, 56     ; sp

    ; Set cur_pcb = pcb_a
    LA   R1, pcb_a
    STW  R1, R0, 12

    ; Install IRQ handler & 200-cycle preemptive timer
    LA   R1, irq_handler
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LI   R1, 200
    LI   R2, MMIO_IRQ_PERIOD
    STW  R1, R2, 0

    ; Launch Task A via ERET!
    LA   R1, task_a
    LI   R2, MMIO_EPC
    STW  R1, R2, 0
    LI   SP, 0x00308000
    ERET

; Task A: continuously increments cnt_a (no yields!)
task_a:
    LA   R5, cnt_a
ta_loop:
    LDW  R6, R5, 0
    ADDI R6, R6, 1
    STW  R6, R5, 0
    JMP  ta_loop

; Task B: continuously increments cnt_b (no yields!)
task_b:
    LA   R5, cnt_b
tb_loop:
    LDW  R6, R5, 0
    ADDI R6, R6, 1
    STW  R6, R5, 0
    JMP  tb_loop

irq_handler:
    STW  R1, R0, 4
    STW  R2, R0, 8
    LDW  R1, R0, 12     ; cur_pcb
    LDW  R2, R0, 4
    STW  R2, R1, 4
    LDW  R2, R0, 8
    STW  R2, R1, 8
    STW  R3, R1, 12
    STW  R4, R1, 16
    STW  R5, R1, 20
    STW  R6, R1, 24
    STW  R7, R1, 28
    STW  R8, R1, 32
    STW  R9, R1, 36
    STW  R10, R1, 40
    STW  R11, R1, 44
    STW  R12, R1, 48
    STW  R13, R1, 52
    STW  R14, R1, 56
    STW  R15, R1, 60
    LI   R2, MMIO_EPC
    LDW  R2, R2, 0
    STW  R2, R1, 64

    ; Count IRQs; stop at 10
    LA   R3, irq_cnt
    LDW  R4, R3, 0
    ADDI R4, R4, 1
    STW  R4, R3, 0
    LI   R5, 10
    BGE  R4, R5, irq_finish

    ; Toggle pcb_a <-> pcb_b
    LA   R2, pcb_a
    BEQ  R1, R2, sw_to_b
    STW  R2, R0, 12
    MOV  R1, R2
    JMP  do_restore
sw_to_b:
    LA   R2, pcb_b
    STW  R2, R0, 12
    MOV  R1, R2

do_restore:
    LDW  R2, R1, 64
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LDW  R3, R1, 12
    LDW  R4, R1, 16
    LDW  R5, R1, 20
    LDW  R6, R1, 24
    LDW  R7, R1, 28
    LDW  R8, R1, 32
    LDW  R9, R1, 36
    LDW  R10, R1, 40
    LDW  R11, R1, 44
    LDW  R12, R1, 48
    LDW  R13, R1, 52
    LDW  R14, R1, 56
    LDW  R15, R1, 60
    LDW  R2, R1, 8
    LDW  R1, R1, 4
    ERET

irq_finish:
    ; Verify both cnt_a > 50 and cnt_b > 50!
    LA   R1, cnt_a
    LDW  R1, R1, 0
    LA   R2, cnt_b
    LDW  R2, R2, 0
    LI   R3, 50
    BLT  R1, R3, fail
    BLT  R2, R3, fail
    LA   R1, msg_ok
    JMP  print_and_halt
fail:
    LA   R1, msg_fail
print_and_halt:
    LI   R2, MMIO_SER_OUT
ploop:
    LDBU R3, R1, 0
    BEQ  R3, R0, done
    STW  R3, R2, 0
    ADDI R1, R1, 1
    JMP  ploop
done:
    HALT

.algn
cnt_a:    .word 0
cnt_b:    .word 0
irq_cnt:  .word 0
pcb_a:    .zero 80
pcb_b:    .zero 80
msg_ok:   .strz "PREEMPTIVE IRQ+ERET PASS!\n"
msg_fail: .strz "IRQ FAIL!\n"
.algn
