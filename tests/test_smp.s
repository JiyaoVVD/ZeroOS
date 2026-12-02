; =============================================================================
; ZS-32 v5.0 Hardware Dual-Core SMP & Atomic Spinlock Verification (tests/test_smp.s)
; Core 0 & Core 1 concurrently increment a shared RAM counter 5000 times each
; protected by Hardware Test-And-Set Spinlock MMIO_LOCK0, verifying:
;   1. MMIO_CORE_ID == 0 on Core 0 and 1 on Core 1
;   2. Exact race-free final sum == 10000
;   3. Core 1 cycle counter > 0
; =============================================================================

.equ MMIO_SER_OUT    0x003F0024
.equ MMIO_EXIT       0x003F0050
.equ MMIO_CORE_ID    0x003F00B8
.equ MMIO_CPU1_ENTRY 0x003F00BC
.equ MMIO_CPU1_SP    0x003F00C0
.equ MMIO_CPU1_START 0x003F00C4
.equ MMIO_CPU1_CYC   0x003F00C8
.equ MMIO_LOCK0      0x003F00D0

.equ SHARED_CNT      0x00100000
.equ CPU1_DONE       0x00100004
.equ CPU1_SEEN_ID    0x00100008
.equ CPU1_STACK      0x0036FFF0

    JMP  _start

_start:
    ; Verify Core 0 ID == 0
    LI   R1, MMIO_CORE_ID
    LDW  R2, R1, 0
    BNE  R2, R0, _fail

    ; Clear shared state
    LI   R1, SHARED_CNT
    STW  R0, R1, 0
    STW  R0, R1, 4
    STW  R0, R1, 8

    ; Cold-boot Core 1!
    LA   R2, _cpu1_entry
    LI   R1, MMIO_CPU1_ENTRY
    STW  R2, R1, 0
    LI   R2, CPU1_STACK
    LI   R1, MMIO_CPU1_SP
    STW  R2, R1, 0
    LI   R2, 1
    LI   R1, MMIO_CPU1_START
    STW  R2, R1, 0

    ; Core 0 executes 5000 spinlock-protected increments in parallel with Core 1!
    LI   R5, 5000
    LI   R6, MMIO_LOCK0
    LI   R7, SHARED_CNT
_c0_loop:
_c0_acq:
    LDW  R2, R6, 0
    BEQ  R2, R0, _c0_acq
    LDW  R3, R7, 0
    ADDI R3, R3, 1
    STW  R3, R7, 0
    STW  R0, R6, 0
    ADDI R5, R5, -1
    BNE  R5, R0, _c0_loop

    ; Wait for Core 1 to finish
_wait_c1:
    LDW  R2, R7, 4
    BEQ  R2, R0, _wait_c1

    ; Verify CPU1_SEEN_ID == 1
    LDW  R2, R7, 8
    LI   R3, 1
    BNE  R2, R3, _fail

    ; Verify SHARED_CNT == 10000
    LDW  R2, R7, 0
    LI   R3, 10000
    BNE  R2, R3, _fail

    ; Verify Core 1 cycles > 0
    LI   R1, MMIO_CPU1_CYC
    LDW  R2, R1, 0
    BEQ  R2, R0, _fail

    LA   R1, msg_pass
    CALL _puts
    LI   R1, MMIO_EXIT
    STW  R0, R1, 0
    HALT

_fail:
    LA   R1, msg_fail
    CALL _puts
    LI   R2, 1
    LI   R1, MMIO_EXIT
    STW  R2, R1, 0
    HALT

; Core 1 Worker Entry Point!
_cpu1_entry:
    LI   R1, MMIO_CORE_ID
    LDW  R2, R1, 0
    LI   R7, SHARED_CNT
    STW  R2, R7, 8          ; CPU1_SEEN_ID = Core 1 ID (must be 1)

    LI   R5, 5000
    LI   R6, MMIO_LOCK0
_c1_loop:
_c1_acq:
    LDW  R2, R6, 0
    BEQ  R2, R0, _c1_acq
    LDW  R3, R7, 0
    ADDI R3, R3, 1
    STW  R3, R7, 0
    STW  R0, R6, 0
    ADDI R5, R5, -1
    BNE  R5, R0, _c1_loop

    LI   R2, 1
    STW  R2, R7, 4          ; CPU1_DONE = 1
    HALT                    ; Parks Core 1 cleanly!

_puts:
    LI   R3, MMIO_SER_OUT
_puts_lp:
    LDBU R2, R1, 0
    BEQ  R2, R0, _puts_done
    STW  R2, R3, 0
    ADDI R1, R1, 1
    JMP  _puts_lp
_puts_done:
    RET

msg_pass:
    .strz "DUAL-CORE SMP + SPINLOCK PASS!\n"
msg_fail:
    .strz "SMP FAIL!\n"
