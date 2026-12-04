; =============================================================================
; ZeroOS 21.0 3D Graphics Engine Shared Library PLT Header (/lib/libgl.zso)
; Mapped Read-Only Zero-Copy across ALL User-Space Processes at VA 0x002B0000!
;   0x002B0000 : Magic 0x4F535A01 ("ZSO\x01")
;   0x002B0004 : Export Count (10)
;   0x002B0008..0x002B002C : 4-byte PLT Trampolines (Slots 0..9)
; =============================================================================
.org 0x002B0000

_gl_header:
    .word 0x4F535A01
    .word 10

_gl_plt:
    JMP _F_gl_version        ; Slot 0 (0x002B0008)
    JMP _F_gl_init           ; Slot 1 (0x002B000C)
    JMP _F_gl_clear          ; Slot 2 (0x002B0010)
    JMP _F_gl_mat4_identity  ; Slot 3 (0x002B0014)
    JMP _F_gl_mat4_mul       ; Slot 4 (0x002B0018)
    JMP _F_gl_mat4_rot_y     ; Slot 5 (0x002B001C)
    JMP _F_gl_mat4_rot_x     ; Slot 6 (0x002B0020)
    JMP _F_gl_mat4_persp     ; Slot 7 (0x002B0024)
    JMP _F_gl_project_vtx    ; Slot 8 (0x002B0028)
    JMP _F_gl_draw_tri       ; Slot 9 (0x002B002C)
