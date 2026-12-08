; =============================================================================
; ZeroOS 26.0 Shared Math Runtime PLT Header (/lib/libmath.zso) - ZSO 2.0
; Mapped Read-Only Zero-Copy across ALL User-Space Processes at VA 0x002E0000!
; =============================================================================
.org 0x002E0000

_math_header:
    .word 0x4F535A01
    .word 8

_math_plt:
    JMP _F_math_so_version   ; Slot 0 (0x002E0008)
    JMP _F_math_so_sin256    ; Slot 1 (0x002E000C)
    JMP _F_math_so_cos256    ; Slot 2 (0x002E0010)
    JMP _F_math_so_clamp     ; Slot 3 (0x002E0014)
    JMP _F_math_so_lerp      ; Slot 4 (0x002E0018)
    JMP _F_math_so_dot3      ; Slot 5 (0x002E001C)
    JMP _F_math_so_isqrt     ; Slot 6 (0x002E0020)
    JMP _F_math_so_pack_rgb  ; Slot 7 (0x002E0024)
