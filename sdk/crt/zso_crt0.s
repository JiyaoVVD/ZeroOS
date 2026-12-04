; =============================================================================
; ZeroOS 20.0 System Shared Library PLT Header (/lib/libzero.zso)
; Mapped Read-Only Zero-Copy across ALL User-Space Processes at VA 0x002A0000!
;   0x002A0000 : Magic 0x4F535A01 ("ZSO\x01")
;   0x002A0004 : Export Count (8)
;   0x002A0008..0x002A0024 : 4-byte PLT Trampolines (Slots 0..7)
; =============================================================================
.org 0x002A0000

_zso_header:
    .word 0x4F535A01
    .word 9

_zso_plt:
    JMP _F_zso_version          ; Slot 0 (0x002A0008)
    JMP _F_zso_crc16            ; Slot 1 (0x002A000C)
    JMP _F_zso_fnv1a            ; Slot 2 (0x002A0010)
    JMP _F_zso_lz77_compress    ; Slot 3 (0x002A0014)
    JMP _F_zso_lz77_decompress  ; Slot 4 (0x002A0018)
    JMP _F_zso_lerp_rgb         ; Slot 5 (0x002A001C)
    JMP _F_zso_draw_grad_rect   ; Slot 6 (0x002A0020)
    JMP _F_zso_draw_zspr        ; Slot 7 (0x002A0024)
    JMP _F_zso_sha256           ; Slot 8 (0x002A0028)
