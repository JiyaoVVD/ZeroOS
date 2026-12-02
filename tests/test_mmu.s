; Hardware MMU Paging, Virtual-to-Physical Relocation & Page Fault Unit Test
; Tests:
;   1. Virtual 0x00080000 -> Physical 0x00400000 relocation in User Mode
;   2. User read of Kernel 0x00000000 -> Hardware Page Fault (cause=3, addr=0x0)
;   3. User write to MMIO 0x003F0050  -> Hardware Page Fault (cause=3, addr=0x3F0050)
.equ MMIO_SER_OUT    0x003F0024
.equ MMIO_EPC        0x003F0058
.equ MMIO_IRQ_CAUSE  0x003F008C
.equ MMIO_PTBR       0x003F0098
.equ MMIO_MMU_EN     0x003F009C
.equ MMIO_NEXT_PRIV  0x003F00A0
.equ MMIO_FAULT_VEC  0x003F00A4
.equ MMIO_FAULT_ADDR 0x003F00A8

.equ PT_PHYS         0x00190000
.equ ARENA_PHYS      0x00400000

_start:
    ; Zero page table (4 KB at 0x00190000)
    LI   R1, PT_PHYS
    LI   R2, 4096
zpt:
    STW  R0, R1, 0
    ADDI R1, R1, 4
    ADDI R2, R2, -4
    BNE  R2, R0, zpt

    ; Map Virtual Page 0x80 (VA 0x00080000) -> Physical 0x00400000 | PTE_V|W|U (7)
    LI   R1, PT_PHYS
    LI   R2, 0x00400007
    STW  R2, R1, 512        ; 0x80 * 4 = 512!

    ; Copy user_code (16 instructions = 64 bytes) into Physical 0x00400000
    LA   R1, user_code
    LI   R2, ARENA_PHYS
    LI   R3, 16
cpy_u:
    LDW  R4, R1, 0
    STW  R4, R2, 0
    ADDI R1, R1, 4
    ADDI R2, R2, 4
    ADDI R3, R3, -1
    BNE  R3, R0, cpy_u

    ; Clear physical 0x00080100 to verify user write goes to 0x00400100, NOT 0x00080100!
    LI   R1, 0x00080100
    STW  R0, R1, 0

    ; Configure MMU, Fault Handler, PTBR, NextPriv=USER, EPC=0x00080000
    LA   R1, fault_handler
    LI   R2, MMIO_FAULT_VEC
    STW  R1, R2, 0

    LI   R1, PT_PHYS
    LI   R2, MMIO_PTBR
    STW  R1, R2, 0

    LI   R1, 1
    LI   R2, MMIO_MMU_EN
    STW  R1, R2, 0

    LI   R1, 1
    LI   R2, MMIO_NEXT_PRIV
    STW  R1, R2, 0

    LI   R1, 0x00080000
    LI   R2, MMIO_EPC
    STW  R1, R2, 0

    ERET                    ; Enter User Mode at Virtual 0x00080000!

; Executed at Virtual 0x00080000 (Physical 0x00400000) in User Mode!
user_code:
    LI   R1, 0x12345678     ; 0x080000 (8 B)
    LI   R2, 0x00080100     ; 0x080008 (8 B)
    STW  R1, R2, 0          ; 0x080010 (4 B): writes to VA 0x080100 -> PA 0x400100!
    ; Fault 1: attempt to read Kernel memory 0x00000000!
    LDW  R3, R0, 0          ; 0x080014 (4 B): MUST PAGE FAULT!
    ; Fault 2: attempt to write MMIO_EXIT 0x003F0050!
    LI   R4, 0x003F0050     ; 0x080018 (8 B)
    STW  R1, R4, 0          ; 0x080020 (4 B): MUST PAGE FAULT!
    NOP

fault_handler:
    ; Increment fault stage counter
    LA   R10, stage
    LDW  R11, R10, 0
    ADDI R11, R11, 1
    STW  R11, R10, 0

    ; Check cause == 3 (Page Fault)
    LI   R1, MMIO_IRQ_CAUSE
    LDW  R1, R1, 0
    LI   R2, 3
    BNE  R1, R2, fail

    LI   R1, 1
    BEQ  R11, R1, chk_f1
    LI   R1, 2
    BEQ  R11, R1, chk_f2
    JMP  fail

chk_f1:
    ; Verify FAULT_ADDR == 0x00000000 (Kernel read blocked!)
    LI   R1, MMIO_FAULT_ADDR
    LDW  R1, R1, 0
    BNE  R1, R0, fail
    ; Verify VA->PA relocation worked: PA 0x400100 == 0x12345678 and PA 0x080100 == 0!
    LI   R1, 0x00400100
    LDW  R1, R1, 0
    LI   R2, 0x12345678
    BNE  R1, R2, fail
    LI   R1, 0x00080100
    LDW  R1, R1, 0
    BNE  R1, R0, fail
    ; Resume User Mode at next instruction (0x00080018) to test MMIO protection!
    LI   R1, 0x00080018
    LI   R2, MMIO_EPC
    STW  R1, R2, 0
    LI   R1, 1
    LI   R2, MMIO_NEXT_PRIV
    STW  R1, R2, 0
    ERET

chk_f2:
    ; Verify FAULT_ADDR == 0x003F0050 (User MMIO write blocked!)
    LI   R1, MMIO_FAULT_ADDR
    LDW  R1, R1, 0
    LI   R2, 0x003F0050
    BNE  R1, R2, fail
    LA   R1, msg_ok
    JMP  print_done

fail:
    LA   R1, msg_fail
print_done:
    LI   R2, MMIO_SER_OUT
pl:
    LDBU R3, R1, 0
    BEQ  R3, R0, pdone
    STW  R3, R2, 0
    ADDI R1, R1, 1
    JMP  pl
pdone:
    HALT

.algn
stage:    .word 0
msg_ok:   .strz "HARDWARE MMU + PAGE FAULT ISOLATION PASS!\n"
msg_fail: .strz "MMU TEST FAIL!\n"
.algn
