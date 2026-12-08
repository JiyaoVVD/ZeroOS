; =============================================================================
; ZeroOS 26.0 Shared Core Runtime PLT Header (/lib/libcore.zso) - ZSO 2.0
; Mapped Read-Only Zero-Copy across ALL User-Space Processes at VA 0x002D0000!
; =============================================================================
.org 0x002D0000

_core_header:
    .word 0x4F535A01
    .word 8

_core_plt:
    JMP _F_core_so_version     ; Slot 0 (0x002D0008)
    JMP _F_core_so_fmt_clock   ; Slot 1 (0x002D000C)
    JMP _F_core_so_fmt_date    ; Slot 2 (0x002D0010)
    JMP _F_core_so_str_cat     ; Slot 3 (0x002D0014)
    JMP _F_core_so_int_to_str  ; Slot 4 (0x002D0018)
    JMP _F_core_so_fnv1a       ; Slot 5 (0x002D001C)
    JMP _F_core_so_str_eq_ci   ; Slot 6 (0x002D0020)
    JMP _F_core_so_csv_int     ; Slot 7 (0x002D0024)
