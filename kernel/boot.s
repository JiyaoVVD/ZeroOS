; =============================================================================
; ZeroOS 3.0 Microkernel Boot, MMU Context Switcher, Page Fault & ECALL Traps
; Resident at Physical 0x00000000 (Kernel Mode).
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
.equ MMIO_IRQ_CAUSE   0x003F008C
.equ MMIO_PREV_IRQ_EN 0x003F0094
.equ MMIO_PTBR        0x003F0098
.equ MMIO_MMU_EN      0x003F009C
.equ MMIO_NEXT_PRIV   0x003F00A0
.equ MMIO_FAULT_VEC   0x003F00A4
.equ MMIO_FAULT_ADDR  0x003F00A8
.equ MMIO_PREV_PRIV   0x003F00B0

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
    ; Register Hardware Trap Vectors: ECALL, Timer IRQ, Page/Protection Fault
    LA   R1, _kernel_trap
    LI   R2, MMIO_TRAP_VEC
    STW  R1, R2, 0

    LA   R1, _irq_handler
    LI   R2, MMIO_IRQ_VEC
    STW  R1, R2, 0

    LA   R1, _fault_handler
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0

    ; Boot ZeroOS 3.0 Microkernel main()
    CALL _F_main

    LI   R2, MMIO_EXIT
    STW  R1, R2, 0
    HALT

; =============================================================================
; Hardware Preemptive Timer IRQ Context Switcher (with MMU PTBR & Privilege!)
; =============================================================================
_irq_handler:
    STW  R1, R0, 4
    STW  R2, R0, 8
    LDW  R1, R0, 12         ; R1 = cur_pcb_ptr
    BEQ  R1, R0, _irq_bail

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

    LI   SP, KERN_IRQ_SP
    CALL _F_kernel_schedule

_restore_cur_pcb:
    LDW  R1, R0, 12         ; R1 = next_pcb
    LDW  R2, R1, 64         ; next.pc
    LI   R3, MMIO_EPC
    STW  R2, R3, 0
    LDW  R2, R1, 68         ; next.ptbr (4KB Page Table)
    LI   R3, MMIO_PTBR
    STW  R2, R3, 0
    LDW  R2, R1, 72         ; next.priv (0=Kernel, 1=User)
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
    ERET                    ; Atomically loads priv + enables IRQ + jumps to EPC!

_irq_bail:
    LI   R2, MMIO_NEXT_PRIV
    STW  R0, R2, 0
    LDW  R2, R0, 8
    LDW  R1, R0, 4
    ERET

; =============================================================================
; Hardware User-Mode Page Fault / Protection Violation Trap Handler
; Isolates & kills ONLY the offending User Process, then ERETs to next healthy PCB!
; =============================================================================
_fault_handler:
    LI   SP, KERN_IRQ_SP
    LI   R1, MMIO_FAULT_ADDR
    LDW  R1, R1, 0
    LI   R2, MMIO_IRQ_CAUSE
    LDW  R2, R2, 0
    LI   R3, MMIO_EPC
    LDW  R3, R3, 0
    PUSH R1
    PUSH R2
    PUSH R3
    CALL _F_kernel_on_fault ; kills offending PID & picks next healthy PCB in mem[0x000C]!
    ADDI SP, SP, 12
    JMP  _restore_cur_pcb

; =============================================================================
; Hardware ECALL Syscall Trap Handler (handles both Kernel & MMU User Mode!)
; =============================================================================
_kernel_trap:
    ; Save R11 in low scratch (0x0004) temporarily — NEVER push onto user VA stack in Kernel Mode!
    STW  R11, R0, 4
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
    LDW  R6,  R0,  4
    STW  R6,  R11, 44       ; original R11
    LI   R6, MMIO_PREV_IRQ_EN
    LDW  R6, R6, 0
    STW  R6, R11, 36        ; prev_irq_en
    LI   R6, MMIO_PREV_PRIV
    LDW  R6, R6, 0
    STW  R6, R11, 40        ; prev_priv

    ; Check SYS_EXIT (num == 0)
    BEQ  R1, R0, _handle_sys_exit

    ; Switch to Kernel Trap Stack & call _F_kernel_syscall(num, a1, a2, a3, a4)
    LI   SP, KERN_TRAP_SP
    PUSH R1
    PUSH R2
    PUSH R3
    PUSH R4
    PUSH R5
    CALL _F_kernel_syscall
    ADDI SP, SP, 20

    ; Restore caller registers (result stays in R1!)
    LI   R11, TRAP_SAVE
    LDW  R6,  R11, 36       ; prev_irq_en
    LDW  R7,  R11, 40       ; prev_priv
    LDW  SP,  R11, 0
    LDW  FP,  R11, 4
    LDW  LR,  R11, 8
    LDW  R8,  R11, 20
    LDW  R9,  R11, 24
    LDW  R10, R11, 28
    LDW  R12, R11, 32
    BNE  R7, R0, _trap_eret_user
    BNE  R6, R0, _trap_eret_kern
    ; Return directly to Kernel Mode with IRQ disabled (fullscreen legacy app)
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R11, R11, 44
    RET

_trap_eret_user:
    LI   R6, MMIO_NEXT_PRIV
    LI   R7, 1
    STW  R7, R6, 0
    LI   R6, MMIO_EPC
    STW  LR, R6, 0
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R11, R11, 44
    ERET

_trap_eret_kern:
    LI   R6, MMIO_NEXT_PRIV
    STW  R0, R6, 0
    LI   R6, MMIO_EPC
    STW  LR, R6, 0
    LDW  R6,  R11, 12
    LDW  R7,  R11, 16
    LDW  R11, R11, 44
    ERET

_handle_sys_exit:
    ; If prev_priv == 1 (MMU User Process), cleanly kill PID & schedule next PCB!
    LI   R11, TRAP_SAVE
    LDW  R6, R11, 40        ; prev_priv
    BEQ  R6, R0, _sys_exit_fullscreen
    LI   SP, KERN_IRQ_SP
    PUSH R2                 ; exit code
    CALL _F_kernel_user_exit
    ADDI SP, SP, 4
    JMP  _restore_cur_pcb

_sys_exit_fullscreen:
    MOV  R1, R2
    JMP  _exec_app_restore

; =============================================================================
; Fullscreen App & Toolchain Launchers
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

_F_get_task_entry:
    PUSH LR
    PUSH FP
    MOV  FP, SP
    LDW  R2, FP, 8          ; 1=term, 2=procmon
    LI   R3, 1
    BEQ  R2, R3, gte_1
    LA   R1, _F_task_procmon
    JMP  gte_ret
gte_1:
    LA   R1, _F_task_term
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
