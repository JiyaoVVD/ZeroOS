; =============================================================================
; ZeroOS 19.0 Quad-Core Symmetric SMP Microkernel Boot, MMU W^X & Traps
;
; Core 0 (BSP): Runs PID 0 (640x400 Compositor) + Fullscreen Launcher.
;   Trap Save: 0x00182000 | Trap SP: 0x00377FF0 | Main SP: 0x0037FFF0
;
; Core 1 (AP1): Symmetric User-Space Worker Core (Global SMP Ready Queue)
;   Trap Save: 0x00182100 | IRQ SP: 0x0036FFF0 | IDLE: 0x0036DFF0 | TRAP: 0x00367FF0
;   Low scratch: 0x0004=r1, 0x0008=r2, 0x000C=_cur_pcb_c1
;
; Core 2 (AP2): Symmetric User-Space Worker Core (Global SMP Ready Queue)
;   Trap Save: 0x00182200 | IRQ SP: 0x00355FF0 | IDLE: 0x00353FF0 | TRAP: 0x00351FF0
;   Low scratch: 0x0014=r1, 0x0018=r2, 0x001C=_cur_pcb_c2
;
; Core 3 (AP3): Symmetric User-Space Worker Core (Global SMP Ready Queue)
;   Trap Save: 0x00182300 | IRQ SP: 0x0034FFF0 | IDLE: 0x0034DFF0 | TRAP: 0x0034BFF0
;   Low scratch: 0x0024=r1, 0x0028=r2, 0x002C=_cur_pcb_c3
;
; PCB offsets (must match struct PCB in kernel/zeroos.z!):
;   0..63 : regs[0..15]
;   64    : pc (EPC)
;   68    : ptbr (4KB Page Table physical addr)
;   72    : priv (0=PRIV_KERN, 1=PRIV_USER)
; =============================================================================

.equ MMIO_EXIT        0x003F0050
.equ MMIO_TRAP_VEC    0x003F0054
.equ MMIO_EPC         0x003F0058
.equ MMIO_IRQ_VEC     0x003F005C
.equ MMIO_IRQ_EN      0x003F0068
.equ MMIO_IRQ_PERIOD  0x003F006C
.equ MMIO_IRQ_CAUSE   0x003F008C
.equ MMIO_PREV_IRQ_EN 0x003F0094
.equ MMIO_PTBR        0x003F0098
.equ MMIO_MMU_EN      0x003F009C
.equ MMIO_NEXT_PRIV   0x003F00A0
.equ MMIO_FAULT_VEC   0x003F00A4
.equ MMIO_FAULT_ADDR  0x003F00A8
.equ MMIO_PREV_PRIV   0x003F00B0
.equ MMIO_CORE_ID     0x003F00B8
.equ MMIO_SMP_SEL     0x003F01A4
.equ MMIO_SMP_ENTRY   0x003F01A8
.equ MMIO_SMP_SP      0x003F01AC
.equ MMIO_SMP_START   0x003F01B0
.equ MMIO_CORE_IDLE   0x003F01E4

.equ TRAP_SAVE_C0     0x00182000
.equ APP_CTX_SAVE     0x00182040
.equ TOOL_CTX_SAVE    0x00182080
.equ TRAP_SAVE_C1     0x00182100
.equ TRAP_SAVE_C2     0x00182200
.equ TRAP_SAVE_C3     0x00182300

.equ KERN_TRAP_SP_C0  0x00377FF0
.equ KERN_IRQ_SP_C1   0x0036FFF0
.equ KERN_IDLE_SP_C1  0x0036DFF0
.equ KERN_TRAP_SP_C1  0x00367FF0
.equ TOOL_SP          0x0035FFF0
.equ KERN_IRQ_SP_C2   0x00355FF0
.equ KERN_IDLE_SP_C2  0x00353FF0
.equ KERN_TRAP_SP_C2  0x00351FF0
.equ KERN_IRQ_SP_C3   0x0034FFF0
.equ KERN_IDLE_SP_C3  0x0034DFF0
.equ KERN_TRAP_SP_C3  0x0034BFF0
.equ USER_SP          0x0033FFF0
.equ USER_ENTRY       0x00080000
.equ TOOL_ENTRY       0x000C0000

.equ IRQ_SLICE_C1     25000
.equ IRQ_SLICE_C2     26000
.equ IRQ_SLICE_C3     27000

    JMP  _start
    .word 0             ; 0x0004: _c1_save_r1
    .word 0             ; 0x0008: _c1_save_r2
    .word 0             ; 0x000C: _cur_pcb_c1
    .word 0             ; 0x0010: pad
    .word 0             ; 0x0014: _c2_save_r1
    .word 0             ; 0x0018: _c2_save_r2
    .word 0             ; 0x001C: _cur_pcb_c2
    .word 0             ; 0x0020: pad
    .word 0             ; 0x0024: _c3_save_r1
    .word 0             ; 0x0028: _c3_save_r2
    .word 0             ; 0x002C: _cur_pcb_c3
    .word 0             ; 0x0030: pad
    .word 0             ; 0x0034: _c4_save_r1 (52)
    .word 0             ; 0x0038: _c4_save_r2 (56)
    .word 0             ; 0x003C: _cur_pcb_c4 (60)
    .word 0             ; 0x0040: pad
    .word 0             ; 0x0044: _c5_save_r1 (68)
    .word 0             ; 0x0048: _c5_save_r2 (72)
    .word 0             ; 0x004C: _cur_pcb_c5 (76)
    .word 0             ; 0x0050: pad
    .word 0             ; 0x0054: _c6_save_r1 (84)
    .word 0             ; 0x0058: _c6_save_r2 (88)
    .word 0             ; 0x005C: _cur_pcb_c6 (92)
    .word 0             ; 0x0060: pad
    .word 0             ; 0x0064: _c7_save_r1 (100)
    .word 0             ; 0x0068: _c7_save_r2 (104)
    .word 0             ; 0x006C: _cur_pcb_c7 (108)
    .word 0             ; 0x0070: pad
    .word 0             ; 0x0074: _c8_save_r1 (116)
    .word 0             ; 0x0078: _c8_save_r2 (120)
    .word 0             ; 0x007C: _cur_pcb_c8 (124)
    .word 0             ; 0x0080: pad
    .word 0             ; 0x0084: _c9_save_r1 (132)
    .word 0             ; 0x0088: _c9_save_r2 (136)
    .word 0             ; 0x008C: _cur_pcb_c9 (140)
    .word 0             ; 0x0090: pad
    .word 0             ; 0x0094: _c10_save_r1 (148)
    .word 0             ; 0x0098: _c10_save_r2 (152)
    .word 0             ; 0x009C: _cur_pcb_c10 (156)
    .word 0             ; 0x00A0: pad
    .word 0             ; 0x00A4: _c11_save_r1 (164)
    .word 0             ; 0x00A8: _c11_save_r2 (168)
    .word 0             ; 0x00AC: _cur_pcb_c11 (172)
    .word 0             ; 0x00B0: pad
    .word 0             ; 0x00B4: _c12_save_r1 (180)
    .word 0             ; 0x00B8: _c12_save_r2 (184)
    .word 0             ; 0x00BC: _cur_pcb_c12 (188)
    .word 0             ; 0x00C0: pad
    .word 0             ; 0x00C4: _c13_save_r1 (196)
    .word 0             ; 0x00C8: _c13_save_r2 (200)
    .word 0             ; 0x00CC: _cur_pcb_c13 (204)
    .word 0             ; 0x00D0: pad
    .word 0             ; 0x00D4: _c14_save_r1 (212)
    .word 0             ; 0x00D8: _c14_save_r2 (216)
    .word 0             ; 0x00DC: _cur_pcb_c14 (220)
    .word 0             ; 0x00E0: pad
    .word 0             ; 0x00E4: _c15_save_r1 (228)
    .word 0             ; 0x00E8: _c15_save_r2 (232)
    .word 0             ; 0x00EC: _cur_pcb_c15 (236)

; =============================================================================
; Core 0 (BSP) Entry Point
; =============================================================================
_start:
    LA   R1, _kernel_trap_c0
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0

    CALL _F_main

    LI   R2, MMIO_EXIT
    STW  R1, R2, 0
    HALT

; smp_boot_cpu1() -> Cold-boots ALL 3 Symmetric AP Cores (Core 1, Core 2, Core 3)!
_F_smp_boot_cpu1:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    STW  R0, R0, 12         ; _cur_pcb_c1 = 0
    STW  R0, R0, 28         ; _cur_pcb_c2 = 0
    STW  R0, R0, 44         ; _cur_pcb_c3 = 0
    STW  R0, R0, 60         ; _cur_pcb_c4 = 0
    STW  R0, R0, 76         ; _cur_pcb_c5 = 0
    STW  R0, R0, 92         ; _cur_pcb_c6 = 0
    STW  R0, R0, 108        ; _cur_pcb_c7 = 0
    STW  R0, R0, 124        ; _cur_pcb_c8 = 0
    STW  R0, R0, 140        ; _cur_pcb_c9 = 0
    STW  R0, R0, 156        ; _cur_pcb_c10 = 0
    STW  R0, R0, 172        ; _cur_pcb_c11 = 0
    STW  R0, R0, 188        ; _cur_pcb_c12 = 0
    STW  R0, R0, 204        ; _cur_pcb_c13 = 0
    STW  R0, R0, 220        ; _cur_pcb_c14 = 0
    STW  R0, R0, 236        ; _cur_pcb_c15 = 0

    ; Boot Core 1 (AP1)
    LI   R1, 1
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu1_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, KERN_IDLE_SP_C1
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    ; Boot Core 2 (AP2)
    LI   R1, 2
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu2_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, KERN_IDLE_SP_C2
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    ; Boot Core 3 (AP3)
    LI   R1, 3
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu3_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, KERN_IDLE_SP_C3
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    ; Boot Core 4..15 (AP4..AP15 - ZS-32 v14.0 16-Core Symmetric SMP! Stacks @ 0x00600000)
    LI   R1, 4
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu4_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x00603FF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 5
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu5_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x0060BFF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 6
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu6_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x00613FF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 7
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu7_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x0061BFF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 8
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu8_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x00623FF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 9
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu9_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x0062BFF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 10
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu10_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x00633FF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 11
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu11_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x0063BFF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 12
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu12_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x00643FF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 13
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu13_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x0064BFF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 14
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu14_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x00653FF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    LI   R1, 15
    LI   R2, MMIO_SMP_SEL
    STW  R1, R2, 0
    LA   R1, _cpu15_boot
    LI   R2, MMIO_SMP_ENTRY
    STW  R1, R2, 0
    LI   R1, 0x0065BFF0
    LI   R2, MMIO_SMP_SP
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_SMP_START
    STW  R1, R2, 0

    MOV  SP, FP
    POP  FP
    POP  LR
    RET

; =============================================================================
; Core 1 (AP1) Boot, Preemptive IRQ, Fault & ECALL Handlers
; =============================================================================
_cpu1_boot:
    LA   R1, _kernel_trap_c1
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_handler_c1
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_handler_c1
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_MMU_EN
    STW  R1, R2, 0
    LI   R1, IRQ_SLICE_C1
    LI   R2, MMIO_IRQ_PERIOD
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_IRQ_EN
    STW  R1, R2, 0
_cpu1_idle:
    LI   R2, MMIO_CORE_IDLE
    STW  R1, R2, 0
    JMP  _cpu1_idle

_irq_handler_c1:
    STW  R1, R0, 4
    STW  R2, R0, 8
    LDW  R1, R0, 12
    BEQ  R1, R0, _c1_sched_only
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
_c1_sched_only:
    LI   SP, KERN_IRQ_SP_C1
    CALL _F_kernel_schedule_c1
_restore_cur_pcb_c1:
    LDW  R1, R0, 12
    BEQ  R1, R0, _c1_eret_idle
    LDW  R2, R1, 64
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LDW  R2, R1, 68
    LI   R3, MMIO_PTBR
    STW  R2, R3, 0
    LDW  R2, R1, 72
    LI   R3, MMIO_NEXT_PRIV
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
_c1_eret_idle:
    LI   R2, MMIO_NEXT_PRIV
    STW  R0, R2, 0
    LA   R2, _cpu1_idle
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LI   SP, KERN_IDLE_SP_C1
    ERET

_fault_handler_c1:
    STW  R1, R0, 4
    STW  R2, R0, 8
    LDW  R1, R0, 12
    BEQ  R1, R0, _c1_fault_call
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
_c1_fault_call:
    LI   SP, KERN_IRQ_SP_C1
    LI   R1, MMIO_FAULT_ADDR
    LDW  R1, R1, 0
    LI   R2, MMIO_IRQ_CAUSE
    LDW  R2, R2, 0
    LI   R3, MMIO_EPC
    LDW  R3, R3, 0
    PUSH R1
    PUSH R2
    PUSH R3
    CALL _F_kernel_on_fault
    ADDI SP, SP, 12
    JMP  _restore_cur_pcb_c1

_kernel_trap_c1:
    STW  R11, R0, 4
    LI   R11, TRAP_SAVE_C1
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32
    STW  LR,  R11, 36
    LDW  R6,  R0,  4
    STW  R6,  R11, 44
    BEQ  R1, R0, _c1_sys_exit
    LI   SP, KERN_TRAP_SP_C1
    PUSH R1
    PUSH R2
    PUSH R3
    PUSH R4
    PUSH R5
    CALL _F_kernel_syscall
    ADDI SP, SP, 20
    LI   R11, TRAP_SAVE_C1
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    LI   R6, MMIO_NEXT_PRIV
    LI   R7, 1
    STW  R7, R6, 0
    LDW  R7,  R11, 36
    LI   R6, MMIO_EPC
    STW  R7, R6, 0
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R11, R11, 44
    ERET
_c1_sys_exit:
    LI   SP, KERN_IRQ_SP_C1
    PUSH R2
    CALL _F_kernel_user_exit
    ADDI SP, SP, 4
    JMP  _restore_cur_pcb_c1

; =============================================================================
; Core 2 (AP2) Boot, Preemptive IRQ, Fault & ECALL Handlers
; =============================================================================
_cpu2_boot:
    LA   R1, _kernel_trap_c2
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_handler_c2
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_handler_c2
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_MMU_EN
    STW  R1, R2, 0
    LI   R1, IRQ_SLICE_C2
    LI   R2, MMIO_IRQ_PERIOD
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_IRQ_EN
    STW  R1, R2, 0
_cpu2_idle:
    LI   R2, MMIO_CORE_IDLE
    STW  R1, R2, 0
    JMP  _cpu2_idle

_irq_handler_c2:
    STW  R1, R0, 20
    STW  R2, R0, 24
    LDW  R1, R0, 28
    BEQ  R1, R0, _c2_sched_only
    LDW  R2, R0, 20
    STW  R2, R1, 4
    LDW  R2, R0, 24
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
_c2_sched_only:
    LI   SP, KERN_IRQ_SP_C2
    CALL _F_kernel_schedule_c1
_restore_cur_pcb_c2:
    LDW  R1, R0, 28
    BEQ  R1, R0, _c2_eret_idle
    LDW  R2, R1, 64
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LDW  R2, R1, 68
    LI   R3, MMIO_PTBR
    STW  R2, R3, 0
    LDW  R2, R1, 72
    LI   R3, MMIO_NEXT_PRIV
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
_c2_eret_idle:
    LI   R2, MMIO_NEXT_PRIV
    STW  R0, R2, 0
    LA   R2, _cpu2_idle
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LI   SP, KERN_IDLE_SP_C2
    ERET

_fault_handler_c2:
    STW  R1, R0, 20
    STW  R2, R0, 24
    LDW  R1, R0, 28
    BEQ  R1, R0, _c2_fault_call
    LDW  R2, R0, 20
    STW  R2, R1, 4
    LDW  R2, R0, 24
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
_c2_fault_call:
    LI   SP, KERN_IRQ_SP_C2
    LI   R1, MMIO_FAULT_ADDR
    LDW  R1, R1, 0
    LI   R2, MMIO_IRQ_CAUSE
    LDW  R2, R2, 0
    LI   R3, MMIO_EPC
    LDW  R3, R3, 0
    PUSH R1
    PUSH R2
    PUSH R3
    CALL _F_kernel_on_fault
    ADDI SP, SP, 12
    JMP  _restore_cur_pcb_c2

_kernel_trap_c2:
    STW  R11, R0, 20
    LI   R11, TRAP_SAVE_C2
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32
    STW  LR,  R11, 36
    LDW  R6,  R0,  20
    STW  R6,  R11, 44
    BEQ  R1, R0, _c2_sys_exit
    LI   SP, KERN_TRAP_SP_C2
    PUSH R1
    PUSH R2
    PUSH R3
    PUSH R4
    PUSH R5
    CALL _F_kernel_syscall
    ADDI SP, SP, 20
    LI   R11, TRAP_SAVE_C2
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    LI   R6, MMIO_NEXT_PRIV
    LI   R7, 1
    STW  R7, R6, 0
    LDW  R7,  R11, 36
    LI   R6, MMIO_EPC
    STW  R7, R6, 0
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R11, R11, 44
    ERET
_c2_sys_exit:
    LI   SP, KERN_IRQ_SP_C2
    PUSH R2
    CALL _F_kernel_user_exit
    ADDI SP, SP, 4
    JMP  _restore_cur_pcb_c2

; =============================================================================
; Core 3 (AP3) Boot, Preemptive IRQ, Fault & ECALL Handlers
; =============================================================================
_cpu3_boot:
    LA   R1, _kernel_trap_c3
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_handler_c3
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_handler_c3
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_MMU_EN
    STW  R1, R2, 0
    LI   R1, IRQ_SLICE_C3
    LI   R2, MMIO_IRQ_PERIOD
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_IRQ_EN
    STW  R1, R2, 0
_cpu3_idle:
    LI   R2, MMIO_CORE_IDLE
    STW  R1, R2, 0
    JMP  _cpu3_idle

_irq_handler_c3:
    STW  R1, R0, 36
    STW  R2, R0, 40
    LDW  R1, R0, 44
    BEQ  R1, R0, _c3_sched_only
    LDW  R2, R0, 36
    STW  R2, R1, 4
    LDW  R2, R0, 40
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
_c3_sched_only:
    LI   SP, KERN_IRQ_SP_C3
    CALL _F_kernel_schedule_c1
_restore_cur_pcb_c3:
    LDW  R1, R0, 44
    BEQ  R1, R0, _c3_eret_idle
    LDW  R2, R1, 64
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LDW  R2, R1, 68
    LI   R3, MMIO_PTBR
    STW  R2, R3, 0
    LDW  R2, R1, 72
    LI   R3, MMIO_NEXT_PRIV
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
_c3_eret_idle:
    LI   R2, MMIO_NEXT_PRIV
    STW  R0, R2, 0
    LA   R2, _cpu3_idle
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LI   SP, KERN_IDLE_SP_C3
    ERET

_fault_handler_c3:
    STW  R1, R0, 36
    STW  R2, R0, 40
    LDW  R1, R0, 44
    BEQ  R1, R0, _c3_fault_call
    LDW  R2, R0, 36
    STW  R2, R1, 4
    LDW  R2, R0, 40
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
_c3_fault_call:
    LI   SP, KERN_IRQ_SP_C3
    LI   R1, MMIO_FAULT_ADDR
    LDW  R1, R1, 0
    LI   R2, MMIO_IRQ_CAUSE
    LDW  R2, R2, 0
    LI   R3, MMIO_EPC
    LDW  R3, R3, 0
    PUSH R1
    PUSH R2
    PUSH R3
    CALL _F_kernel_on_fault
    ADDI SP, SP, 12
    JMP  _restore_cur_pcb_c3

_kernel_trap_c3:
    STW  R11, R0, 36
    LI   R11, TRAP_SAVE_C3
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32
    STW  LR,  R11, 36
    LDW  R6,  R0,  36
    STW  R6,  R11, 44
    BEQ  R1, R0, _c3_sys_exit
    LI   SP, KERN_TRAP_SP_C3
    PUSH R1
    PUSH R2
    PUSH R3
    PUSH R4
    PUSH R5
    CALL _F_kernel_syscall
    ADDI SP, SP, 20
    LI   R11, TRAP_SAVE_C3
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    LI   R6, MMIO_NEXT_PRIV
    LI   R7, 1
    STW  R7, R6, 0
    LDW  R7,  R11, 36
    LI   R6, MMIO_EPC
    STW  R7, R6, 0
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R11, R11, 44
    ERET
_c3_sys_exit:
    LI   SP, KERN_IRQ_SP_C3
    PUSH R2
    CALL _F_kernel_user_exit
    ADDI SP, SP, 4
    JMP  _restore_cur_pcb_c3

; =============================================================================
; Cores 4..7 (AP4..AP7) Octa-Core SMP Boot, IRQ, Fault & ECALL Handlers (v13.0)
; Per-core stacks: 0x00410000 + ((cid-4) << 15) (IRQ +5FF0, IDLE +3FF0, TRAP +1FF0)
; =============================================================================
_cpu4_boot:
    LA   R1, _trap_c4
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c4
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c4
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 28000
    JMP  _ap_start_hi

_cpu5_boot:
    LA   R1, _trap_c5
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c5
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c5
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 29000
    JMP  _ap_start_hi

_cpu6_boot:
    LA   R1, _trap_c6
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c6
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c6
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 30000
    JMP  _ap_start_hi

_cpu7_boot:
    LA   R1, _trap_c7
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c7
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c7
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 31000
    JMP  _ap_start_hi

_cpu8_boot:
    LA   R1, _trap_c8
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c8
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c8
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 32000
    JMP  _ap_start_hi

_cpu9_boot:
    LA   R1, _trap_c9
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c9
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c9
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 33000
    JMP  _ap_start_hi

_cpu10_boot:
    LA   R1, _trap_c10
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c10
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c10
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 34000
    JMP  _ap_start_hi

_cpu11_boot:
    LA   R1, _trap_c11
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c11
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c11
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 35000
    JMP  _ap_start_hi

_cpu12_boot:
    LA   R1, _trap_c12
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c12
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c12
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 36000
    JMP  _ap_start_hi

_cpu13_boot:
    LA   R1, _trap_c13
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c13
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c13
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 37000
    JMP  _ap_start_hi

_cpu14_boot:
    LA   R1, _trap_c14
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c14
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c14
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 38000
    JMP  _ap_start_hi

_cpu15_boot:
    LA   R1, _trap_c15
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0
    LA   R1, _irq_c15
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0
    LA   R1, _fault_c15
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0
    LI   R1, 39000

_ap_start_hi:
    LI   R2, MMIO_IRQ_PERIOD
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_MMU_EN
    STW  R1, R2, 0
    LI   R2, MMIO_IRQ_EN
    STW  R1, R2, 0
_ap_idle_hi:
    LI   R2, MMIO_CORE_IDLE
    STW  R1, R2, 0
    JMP  _ap_idle_hi

_irq_c4:
    STW  R1, R0, 52
    STW  R2, R0, 56
    LI   R1, 60
    JMP  _ap_irq_hi
_irq_c5:
    STW  R1, R0, 68
    STW  R2, R0, 72
    LI   R1, 76
    JMP  _ap_irq_hi
_irq_c6:
    STW  R1, R0, 84
    STW  R2, R0, 88
    LI   R1, 92
    JMP  _ap_irq_hi
_irq_c7:
    STW  R1, R0, 100
    STW  R2, R0, 104
    LI   R1, 108
    JMP  _ap_irq_hi
_irq_c8:
    STW  R1, R0, 116
    STW  R2, R0, 120
    LI   R1, 124
    JMP  _ap_irq_hi
_irq_c9:
    STW  R1, R0, 132
    STW  R2, R0, 136
    LI   R1, 140
    JMP  _ap_irq_hi
_irq_c10:
    STW  R1, R0, 148
    STW  R2, R0, 152
    LI   R1, 156
    JMP  _ap_irq_hi
_irq_c11:
    STW  R1, R0, 164
    STW  R2, R0, 168
    LI   R1, 172
    JMP  _ap_irq_hi
_irq_c12:
    STW  R1, R0, 180
    STW  R2, R0, 184
    LI   R1, 188
    JMP  _ap_irq_hi
_irq_c13:
    STW  R1, R0, 196
    STW  R2, R0, 200
    LI   R1, 204
    JMP  _ap_irq_hi
_irq_c14:
    STW  R1, R0, 212
    STW  R2, R0, 216
    LI   R1, 220
    JMP  _ap_irq_hi
_irq_c15:
    STW  R1, R0, 228
    STW  R2, R0, 232
    LI   R1, 236
_ap_irq_hi:
    MOV  R2, R1
    LDW  R1, R2, 0
    BEQ  R1, R0, _aph_sched_only
    STW  R3,  R1, 12
    STW  R4,  R1, 16
    STW  R5,  R1, 20
    STW  R6,  R1, 24
    STW  R7,  R1, 28
    STW  R8,  R1, 32
    STW  R9,  R1, 36
    STW  R10, R1, 40
    STW  R11, R1, 44
    STW  R12, R1, 48
    STW  R13, R1, 52
    STW  R14, R1, 56
    STW  R15, R1, 60
    LDW  R3,  R2, -8
    STW  R3,  R1, 4
    LDW  R3,  R2, -4
    STW  R3,  R1, 8
    LI   R3, MMIO_EPC
    LDW  R3, R3, 0
    STW  R3, R1, 64
_aph_sched_only:
    LI   R1, MMIO_CORE_ID
    LDW  R1, R1, 0
    ADDI R1, R1, -4
    SHLI R1, R1, 15
    LI   SP, 0x00605FF0
    ADD  SP, SP, R1
    CALL _F_kernel_schedule_c1
_aph_restore:
    LI   R2, MMIO_CORE_ID
    LDW  R2, R2, 0
    SHLI R2, R2, 4
    ADDI R2, R2, -4
    LDW  R1, R2, 0
    BEQ  R1, R0, _aph_eret_idle
    LDW  R2, R1, 64
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LDW  R2, R1, 68
    LI   R3, MMIO_PTBR
    STW  R2, R3, 0
    LDW  R2, R1, 72
    LI   R3, MMIO_NEXT_PRIV
    STW  R2, R3, 0
    LDW  R3,  R1, 12
    LDW  R4,  R1, 16
    LDW  R5,  R1, 20
    LDW  R6,  R1, 24
    LDW  R7,  R1, 28
    LDW  R8,  R1, 32
    LDW  R9,  R1, 36
    LDW  R10, R1, 40
    LDW  R11, R1, 44
    LDW  R12, R1, 48
    LDW  R13, R1, 52
    LDW  R14, R1, 56
    LDW  R15, R1, 60
    LDW  R2,  R1, 8
    LDW  R1,  R1, 4
    ERET
_aph_eret_idle:
    LI   R2, MMIO_NEXT_PRIV
    STW  R0, R2, 0
    LA   R2, _ap_idle_hi
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LI   R1, MMIO_CORE_ID
    LDW  R1, R1, 0
    ADDI R1, R1, -4
    SHLI R1, R1, 15
    LI   SP, 0x00603FF0
    ADD  SP, SP, R1
    ERET

_fault_c4:
    STW  R1, R0, 52
    STW  R2, R0, 56
    LI   R1, 60
    JMP  _ap_fault_hi
_fault_c5:
    STW  R1, R0, 68
    STW  R2, R0, 72
    LI   R1, 76
    JMP  _ap_fault_hi
_fault_c6:
    STW  R1, R0, 84
    STW  R2, R0, 88
    LI   R1, 92
    JMP  _ap_fault_hi
_fault_c7:
    STW  R1, R0, 100
    STW  R2, R0, 104
    LI   R1, 108
    JMP  _ap_fault_hi
_fault_c8:
    STW  R1, R0, 116
    STW  R2, R0, 120
    LI   R1, 124
    JMP  _ap_fault_hi
_fault_c9:
    STW  R1, R0, 132
    STW  R2, R0, 136
    LI   R1, 140
    JMP  _ap_fault_hi
_fault_c10:
    STW  R1, R0, 148
    STW  R2, R0, 152
    LI   R1, 156
    JMP  _ap_fault_hi
_fault_c11:
    STW  R1, R0, 164
    STW  R2, R0, 168
    LI   R1, 172
    JMP  _ap_fault_hi
_fault_c12:
    STW  R1, R0, 180
    STW  R2, R0, 184
    LI   R1, 188
    JMP  _ap_fault_hi
_fault_c13:
    STW  R1, R0, 196
    STW  R2, R0, 200
    LI   R1, 204
    JMP  _ap_fault_hi
_fault_c14:
    STW  R1, R0, 212
    STW  R2, R0, 216
    LI   R1, 220
    JMP  _ap_fault_hi
_fault_c15:
    STW  R1, R0, 228
    STW  R2, R0, 232
    LI   R1, 236
_ap_fault_hi:
    MOV  R2, R1
    LDW  R1, R2, 0
    BEQ  R1, R0, _aph_fault_call
    STW  R3,  R1, 12
    STW  R4,  R1, 16
    STW  R5,  R1, 20
    STW  R6,  R1, 24
    STW  R7,  R1, 28
    STW  R8,  R1, 32
    STW  R9,  R1, 36
    STW  R10, R1, 40
    STW  R11, R1, 44
    STW  R12, R1, 48
    STW  R13, R1, 52
    STW  R14, R1, 56
    STW  R15, R1, 60
    LDW  R3,  R2, -8
    STW  R3,  R1, 4
    LDW  R3,  R2, -4
    STW  R3,  R1, 8
    LI   R3, MMIO_EPC
    LDW  R3, R3, 0
    STW  R3, R1, 64
_aph_fault_call:
    LI   R1, MMIO_CORE_ID
    LDW  R1, R1, 0
    ADDI R1, R1, -4
    SHLI R1, R1, 15
    LI   SP, 0x00605FF0
    ADD  SP, SP, R1
    LI   R1, MMIO_FAULT_ADDR
    LDW  R1, R1, 0
    LI   R2, MMIO_IRQ_CAUSE
    LDW  R2, R2, 0
    LI   R3, MMIO_EPC
    LDW  R3, R3, 0
    PUSH R1
    PUSH R2
    PUSH R3
    CALL _F_kernel_on_fault
    ADDI SP, SP, 12
    JMP  _aph_restore

_trap_c4:
    STW  R11, R0, 52
    LI   R11, 0x00182400
    JMP  _ap_trap_hi
_trap_c5:
    STW  R11, R0, 68
    LI   R11, 0x00182500
    JMP  _ap_trap_hi
_trap_c6:
    STW  R11, R0, 84
    LI   R11, 0x00182600
    JMP  _ap_trap_hi
_trap_c7:
    STW  R11, R0, 100
    LI   R11, 0x00182700
    JMP  _ap_trap_hi
_trap_c8:
    STW  R11, R0, 116
    LI   R11, 0x00182800
    JMP  _ap_trap_hi
_trap_c9:
    STW  R11, R0, 132
    LI   R11, 0x00182900
    JMP  _ap_trap_hi
_trap_c10:
    STW  R11, R0, 148
    LI   R11, 0x00182A00
    JMP  _ap_trap_hi
_trap_c11:
    STW  R11, R0, 164
    LI   R11, 0x00182B00
    JMP  _ap_trap_hi
_trap_c12:
    STW  R11, R0, 180
    LI   R11, 0x00182C00
    JMP  _ap_trap_hi
_trap_c13:
    STW  R11, R0, 196
    LI   R11, 0x00182D00
    JMP  _ap_trap_hi
_trap_c14:
    STW  R11, R0, 212
    LI   R11, 0x00182E00
    JMP  _ap_trap_hi
_trap_c15:
    STW  R11, R0, 228
    LI   R11, 0x00182F00
_ap_trap_hi:
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32
    STW  LR,  R11, 36
    LI   R6, MMIO_CORE_ID
    LDW  R6, R6, 0
    SHLI R7, R6, 4
    ADDI R7, R7, -12
    LDW  R7, R7, 0
    STW  R7, R11, 44
    BEQ  R1, R0, _aph_sys_exit
    ADDI R6, R6, -4
    SHLI R6, R6, 15
    LI   SP, 0x00601FF0
    ADD  SP, SP, R6
    PUSH R1
    PUSH R2
    PUSH R3
    PUSH R4
    PUSH R5
    CALL _F_kernel_syscall
    ADDI SP, SP, 20
    LI   R6, MMIO_CORE_ID
    LDW  R6, R6, 0
    SHLI R6, R6, 8
    LI   R11, 0x00182000
    ADD  R11, R11, R6
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    LI   R6, MMIO_NEXT_PRIV
    LI   R7, 1
    STW  R7, R6, 0
    LDW  R7,  R11, 36
    LI   R6, MMIO_EPC
    STW  R7, R6, 0
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R11, R11, 44
    ERET
_aph_sys_exit:
    LI   R6, MMIO_CORE_ID
    LDW  R6, R6, 0
    ADDI R6, R6, -4
    SHLI R6, R6, 15
    LI   SP, 0x00605FF0
    ADD  SP, SP, R6
    PUSH R2
    CALL _F_kernel_user_exit
    ADDI SP, SP, 4
    JMP  _aph_restore

; =============================================================================
; Core 0 Hardware ECALL Syscall Handler (Fullscreen Apps: ZDB/SysMon/Game/IDE)
; =============================================================================
_kernel_trap_c0:
    LI   R11, TRAP_SAVE_C0
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32

    BEQ  R1, R0, _c0_sys_exit

    LI   SP, KERN_TRAP_SP_C0
    PUSH R1
    PUSH R2
    PUSH R3
    PUSH R4
    PUSH R5
    CALL _F_kernel_syscall
    ADDI SP, SP, 20

    LI   R11, TRAP_SAVE_C0
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    RET

_c0_sys_exit:
    MOV  R1, R2
    JMP  _exec_app_restore

; =============================================================================
; Fullscreen App & Toolchain Launchers (Core 0 / Spinlock Protected)
; =============================================================================
_F_kernel_exec_app:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LI   R11, APP_CTX_SAVE
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32

    LI   SP, USER_SP
    LI   R1, USER_ENTRY
    JALR LR, R1, 0

_exec_app_restore:
    LI   R11, APP_CTX_SAVE
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    MOV  SP, FP
    POP  FP
    POP  LR
    RET

_F_kernel_run_tool:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LI   R11, TOOL_CTX_SAVE
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32

    LI   SP, TOOL_SP
    LI   R1, TOOL_ENTRY
    JALR LR, R1, 0

    LI   R11, TOOL_CTX_SAVE
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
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
kfm_u:
    BLT  R3, R4, kfm_t
    STW  R2, R1, 0
    STW  R2, R1, 4
    STW  R2, R1, 8
    STW  R2, R1, 12
    ADDI R1, R1, 16
    ADDI R3, R3, -4
    JMP  kfm_u
kfm_t:
    BEQ  R3, R0, kfm_d
    STW  R2, R1, 0
    ADDI R1, R1, 4
    ADDI R3, R3, -1
    JMP  kfm_t
kfm_d:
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
kfc_u:
    BLT  R3, R4, kfc_t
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
    JMP  kfc_u
kfc_t:
    BEQ  R3, R0, kfc_d
    LDW  R5, R2, 0
    STW  R5, R1, 0
    ADDI R1, R1, 4
    ADDI R2, R2, 4
    ADDI R3, R3, -1
    JMP  kfc_t
kfc_d:
    MOV  SP, FP
    POP  FP
    POP  LR
    RET
