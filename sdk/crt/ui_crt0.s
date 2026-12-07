; =============================================================================
; ZeroOS 26.0 Shared UI Widget Library PLT Header (/lib/libui.zso)
; Mapped Read-Only Zero-Copy across ALL User-Space Processes at VA 0x002C0000!
;   0x002C0000 : Magic 0x4F535A01 ("ZSO\x01")
;   0x002C0004 : Export Count (8)
;   0x002C0008..0x002C0024 : 4-byte PLT Trampolines (Slots 0..7)
; =============================================================================
.org 0x002C0000

_ui_header:
    .word 0x4F535A01
    .word 8

_ui_plt:
    JMP _F_ui_so_version       ; Slot 0 (0x002C0008)
    JMP _F_ui_so_blend_rgb     ; Slot 1 (0x002C000C)
    JMP _F_ui_so_fill_rect     ; Slot 2 (0x002C0010)
    JMP _F_ui_so_draw_border   ; Slot 3 (0x002C0014)
    JMP _F_ui_so_draw_panel    ; Slot 4 (0x002C0018)
    JMP _F_ui_so_draw_button   ; Slot 5 (0x002C001C)
    JMP _F_ui_so_draw_progress ; Slot 6 (0x002C0020)
    JMP _F_ui_so_hit_test      ; Slot 7 (0x002C0024)
