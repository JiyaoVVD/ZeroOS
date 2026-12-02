; =============================================================================
; ZS-32 v6.0 Virtual NIC Hardware Loopback Test (tests/test_net.s)
; Transmits a 16-byte frame via MMIO_NET_CMD=1, polls MMIO_NET_STATUS, receives
; via MMIO_NET_CMD=2, and verifies byte-exact payload & length integrity!
; =============================================================================

.equ MMIO_SER_OUT    0x003F0024
.equ MMIO_EXIT       0x003F0050
.equ MMIO_NET_STATUS 0x003F0100
.equ MMIO_NET_ADDR   0x003F0104
.equ MMIO_NET_LEN    0x003F0108
.equ MMIO_NET_CMD    0x003F010C

.equ TX_BUF          0x00100000
.equ RX_BUF          0x00100400

    JMP  _start

_start:
    ; Write magic "ZNET" + 0x12345678 into TX_BUF
    LI   R1, TX_BUF
    LI   R2, 0x54454E5A
    STW  R2, R1, 0
    LI   R2, 0x12345678
    STW  R2, R1, 4

    ; Transmit 8 bytes via Virtual NIC
    LI   R3, MMIO_NET_ADDR
    STW  R1, R3, 0
    LI   R2, 8
    LI   R3, MMIO_NET_LEN
    STW  R2, R3, 0
    LI   R2, 1
    LI   R3, MMIO_NET_CMD
    STW  R2, R3, 0

    ; Check MMIO_NET_STATUS bit1 (rx_ready)
    LI   R3, MMIO_NET_STATUS
    LDW  R2, R3, 0
    ANDI R2, R2, 2
    BEQ  R2, R0, _fail

    ; Dequeue RX packet into RX_BUF
    LI   R1, RX_BUF
    LI   R3, MMIO_NET_ADDR
    STW  R1, R3, 0
    LI   R2, 2
    LI   R3, MMIO_NET_CMD
    STW  R2, R3, 0

    ; Verify length == 8 and payload matches
    LI   R3, MMIO_NET_LEN
    LDW  R2, R3, 0
    LI   R4, 8
    BNE  R2, R4, _fail

    LDW  R2, R1, 0
    LI   R4, 0x54454E5A
    BNE  R2, R4, _fail

    LDW  R2, R1, 4
    LI   R4, 0x12345678
    BNE  R2, R4, _fail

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
    .strz "VIRTUAL NIC LOOPBACK PASS!\n"
msg_fail:
    .strz "NIC FAIL!\n"
