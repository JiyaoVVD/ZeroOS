; =============================================================================
; ZeroOS 2.0 Kernel Startup, Preemptive Timer IRQ Context Switcher & ECALL
; Resident at 0x00000000.
; Low-memory atomic scratch (accessible via R0=0 without clobbering registers):
;   0x00000004 : _irq_save_r1
;   0x00000008 : _irq_save_r2
;   0x0000000C : _cur_pcb_ptr (pointer to currently executing struct PCB)
; =============================================================================

.equ MMIO_TRAP_VEC    0x003F0054
.equ MMIO_EPC         0x003F0058
.equ MMIO_IRQ_VEC     0x003F005C
.equ MMIO_IRQ_EN      0x003F0068
.equ MMIO_PREV_IRQ_EN 0x003F0094
.equ MMIO_EXIT        0x003F0050

.equ TRAP_SAVE        0x00182000
.equ APP_CTX_SAVE     0x00182040
.equ TOOL_CTX_SAVE    0x00182080
.equ KERN_TRAP_SP     0x00377FF0
.equ KERN_IRQ_SP      0x0036FFF0
.equ TOOL_SP          0x0035FFF0
.equ USER_SP          0x0033FFF0
.equ USER_ENTRY       0x00080000
.equ TOOL_ENTRY       0x000C0000

    JMP  _start
    .word 0             ; 0x0004: _irq_save_r1
    .word 0             ; 0x0008: _irq_save_r2
    .word 0             ; 0x000C: _cur_pcb_ptr

_start:
    ; Register ECALL trap handler & Timer IRQ preemptive handler
    LA   R1, _kernel_trap
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0

    LA   R1, _irq_handler
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0

    ; Boot ZeroOS 2.0 Kernel main()
    CALL _F_main

    LI   R2, MMIO_EXIT
    STW  R1, R2, 0
    HALT

; =============================================================================
; Hardware Preemptive Timer IRQ Context Switcher
; Atomically saves all 15 registers + EPC into *mem[0x000C] (cur_pcb),
; invokes _F_kernel_schedule() on KERN_IRQ_SP, restores next PCB, and ERETs!
; =============================================================================
_irq_handler:
    STW  R1, R0, 4
    STW  R2, R0, 8
    LDW  R1, R0, 12         ; R1 = cur_pcb_ptr
    BEQ  R1, R0, _irq_bail  ; safety if cur_pcb unset

    LDW  R2, R0, 4
    STW  R2, R1, 4          ; pcb.regs[1]
    LDW  R2, R0, 8
    STW  R2, R1, 8          ; pcb.regs[2]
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
    STW  R13, R1, 52        ; FP
    STW  R14, R1, 56        ; SP
    STW  R15, R1, 60        ; LR
    LI   R2, MMIO_EPC
    LDW  R2, R2, 0
    STW  R2, R1, 64         ; pcb.pc = EPC

    ; Switch to Kernel IRQ stack and invoke ZLang 2.0 Round-Robin Scheduler!
    LI   SP, KERN_IRQ_SP
    CALL _F_kernel_schedule

    ; Restore next scheduled process from *mem[0x000C]
    LDW  R1, R0, 12
    LDW  R2, R1, 64         ; next.pc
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

_irq_bail:
    LDW  R2, R0, 8
    LDW  R1, R0, 4
    ERET

; =============================================================================
; Hardware ECALL Syscall Trap Handler (IRQs automatically masked by hardware)
; =============================================================================
_kernel_trap:
    BEQ  R1, R0, _sys_exit_unwind

    PUSH R11
    LI   R11, TRAP_SAVE
    STW  SP,  R11, 0
    STW  FP,  R11, 4
    STW  LR,  R11, 8
    STW  R6,  R11, 12
    STW  R7,  R11, 16
    STW  R8,  R11, 20
    STW  R9,  R11, 24
    STW  R10, R11, 28
    STW  R12, R11, 32
    LI   R6, MMIO_PREV_IRQ_EN
    LDW  R6, R6, 0
    STW  R6, R11, 36        ; save prev_irq_en

    LI   SP, KERN_TRAP_SP
    PUSH R1
    PUSH R2
    PUSH R3
    PUSH R4
    PUSH R5
    CALL _F_kernel_syscall
    ADDI SP, SP, 20

    LI   R11, TRAP_SAVE
    LDW  R6,  R11, 36       ; prev_irq_en
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R7,  R11, 16
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    BNE  R6, R0, _trap_eret
    LDW  R6,  R11, 12
    POP  R11
    RET

_trap_eret:
    ; Atomically re-enable IRQ and return to LR via EPC + ERET!
    LI   R6, MMIO_EPC
    STW  LR, R6, 0
    LDW  R6, R11, 12
    POP  R11
    ERET

_sys_exit_unwind:
    MOV  R1, R2
    JMP  _exec_app_restore

; =============================================================================
; Fullscreen App & In-OS Toolchain Launchers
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

; Helper to get function code address of windowed tasks (called from ZLang 2.0)
_F_get_task_entry:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R2, FP, 8          ; kind: 1=term, 2=procmon, 3=bounce, 4=wave
    LI   R3, 1
    BEQ  R2, R3, gte_1
    LI   R3, 2
    BEQ  R2, R3, gte_2
    LI   R3, 3
    BEQ  R2, R3, gte_3
    LA   R1, _F_task_wave
    JMP  gte_ret
gte_1:
    LA   R1, _F_task_term
    JMP  gte_ret
gte_2:
    LA   R1, _F_task_procmon
    JMP  gte_ret
gte_3:
    LA   R1, _F_task_bounce
gte_ret:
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
