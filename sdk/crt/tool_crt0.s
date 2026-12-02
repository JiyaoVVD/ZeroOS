; =============================================================================
; ZeroOS In-OS Toolchain Startup (05_sdk/tool_crt0.s)
; Loaded by ZeroOS Kernel into Toolchain Slot at 0x000C0000 (zsc2.tool / zsasm2.tool)
; Allows User Apps at 0x00080000 (e.g. Code Studio) to invoke SYS_BUILD safely!
; =============================================================================
.org 0x000C0000

_tool_start:
    PUSH LR
    CALL _F_main
    POP  LR
    RET
