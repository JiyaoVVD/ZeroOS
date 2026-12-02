; =============================================================================
; ZeroStack Stage 3: zsc.s (ZLang High-Level Language Compiler)
; Written in ZS-32 Assembly, assembled by Stage-2 zsasm.bin inside zsvm.exe!
;
; Compiles ZLang (.z) source from MMIO_SER_IN -> ZS-32 Assembly on MMIO_SER_OUT.
;
; Memory Layout:
;   0x00100000 : Source buffer (up to 512 KB)
;   0x00180000 : TOK_STR (R12, up to 1024 B)
;   0x00180800 : G_STATE struct (R11, 256 B)
;   0x00180A00 : LOOP_BRK[32] (128 B) & LOOP_CNT[32] (128 B)
;   0x00180C00 : NAME_SAV (256 B) & PARAMS_BUF (16*32 = 512 B)
;   0x00190000 : GSYM table (up to 2048 entries * 40 B: [0..31] name, [32] kind, [36] val)
;   0x001E0000 : LSYM table (up to 256 entries * 40 B: [0..31] name, [32] kind, [36] fp_off)
;   0x00200000 : DATA_BUF (deferred data section, up to 896 KB)
; =============================================================================

.equ MMIO_SER_IN   0x003F0020
.equ MMIO_SER_OUT  0x003F0024
.equ MMIO_DBG_OUT  0x003F0028
.equ MMIO_EXIT     0x003F0050

.equ SRC_BUF       0x00100000
.equ TOK_STR       0x00180000
.equ G_STATE       0x00180800
.equ LOOP_BRK      0x00180A00
.equ LOOP_CNT      0x00180A80
.equ PARAMS_BUF    0x00180C00
.equ GSYM_BASE     0x00190000
.equ LSYM_BASE     0x001E0000
.equ DATA_BUF      0x00200000

; G_STATE offsets (relative to R11)
.equ ST_SRC_P      0
.equ ST_TOK        4
.equ ST_TOK_VAL    8
.equ ST_GSYM_N     12
.equ ST_LSYM_N     16
.equ ST_LOC_OFF    20
.equ ST_LBL_ID     24
.equ ST_STR_ID     28
.equ ST_DATA_P     32
.equ ST_LOOP_SP    36
.equ ST_LINE       40
.equ ST_OUT_MODE   44

; Token constants
.equ TK_EOF        0
.equ TK_NUM        1
.equ TK_IDENT      2
.equ TK_STR        3
.equ TK_EQ         128
.equ TK_NE         129
.equ TK_LE         130
.equ TK_GE         131
.equ TK_SHL        132
.equ TK_SAR        133
.equ TK_SHR        134
.equ TK_ANDAND     135
.equ TK_OROR       136
.equ TK_PLUSEQ     137
.equ TK_MINUSEQ    138

.equ TK_FUNC       150
.equ TK_VAR        151
.equ TK_CONST      152
.equ TK_BYTE       153
.equ TK_TABLE      154
.equ TK_BYTES      155
.equ TK_IF         156
.equ TK_ELSE       157
.equ TK_WHILE      158
.equ TK_FOR        159
.equ TK_RETURN     160
.equ TK_BREAK      161
.equ TK_CONTINUE   162

; Global symbol kinds
.equ GK_CONST      1
.equ GK_VAR        2
.equ GK_IARR       3
.equ GK_BARR       4

; =============================================================================
; Entry Point
; =============================================================================
start:
    LI   R10, MMIO_SER_OUT
    LI   R11, G_STATE
    LI   R12, TOK_STR

    ; Zero G_STATE (16 words)
    LI   R1, 0
    LI   R2, 64
zero_st:
    ADD  R3, R11, R1
    STW  R0, R3, 0
    ADDI R1, R1, 4
    BLT  R1, R2, zero_st

    LI   R1, 1
    STW  R1, R11, ST_LINE
    LI   R1, DATA_BUF
    STW  R1, R11, ST_DATA_P

    ; Read entire source from MMIO_SER_IN into SRC_BUF
    LI   R1, SRC_BUF
    STW  R1, R11, ST_SRC_P
read_src:
    LDW  R2, R10, -4        ; MMIO_SER_IN
    BLT  R2, R0, read_src_done
    STB  R2, R1, 0
    ADDI R1, R1, 1
    JMP  read_src
read_src_done:
    STB  R0, R1, 0

    ; Emit header comment
    LA   R1, s_hdr
    CALL emit_str

    ; Prime first token and parse program
    CALL next_tok
    CALL parse_program

    ; Flush deferred data section to MMIO_SER_OUT
    STW  R0, R11, ST_OUT_MODE
    LA   R1, s_data_hdr
    CALL emit_str
    LI   R1, DATA_BUF
    LDW  R2, R11, ST_DATA_P
flush_data:
    BGE  R1, R2, flush_done
    LDBU R3, R1, 0
    STW  R3, R10, 0
    ADDI R1, R1, 1
    JMP  flush_data
flush_done:
    HALT

; =============================================================================
; Output Helpers (respect ST_OUT_MODE: 0=SER_OUT, 1=DATA_BUF)
; =============================================================================
; emit_ch(R1 = char)
emit_ch:
    LDW  R2, R11, ST_OUT_MODE
    BNE  R2, R0, ec_data
    STW  R1, R10, 0
    RET
ec_data:
    LDW  R3, R11, ST_DATA_P
    STB  R1, R3, 0
    ADDI R3, R3, 1
    STW  R3, R11, ST_DATA_P
    RET

; emit_str(R1 = ptr)
emit_str:
    PUSH LR
    PUSH R6
    MOV  R6, R1
es_loop:
    LDBU R1, R6, 0
    BEQ  R1, R0, es_done
    CALL emit_ch
    ADDI R6, R6, 1
    JMP  es_loop
es_done:
    POP  R6
    POP  LR
    RET

; emit_nl()
emit_nl:
    PUSH LR
    LI   R1, 10
    CALL emit_ch
    POP  LR
    RET

; emit_num(R1 = signed int32)
emit_num:
    PUSH LR
    PUSH R6
    PUSH R7
    MOV  R6, R1
    BGE  R6, R0, en_pos
    ; handle INT32_MIN or negative
    LI   R1, 45             ; '-'
    CALL emit_ch
    SUB  R6, R0, R6
en_pos:
    ; convert unsigned R6 to decimal digits on stack
    LI   R7, 0              ; digit count
    LI   R3, 10
en_div:
    UMOD R2, R6, R3
    UDIV R6, R6, R3
    ADDI R2, R2, 48
    PUSH R2
    ADDI R7, R7, 1
    BNE  R6, R0, en_div
en_prt:
    POP  R1
    CALL emit_ch
    ADDI R7, R7, -1
    BNE  R7, R0, en_prt
    POP  R7
    POP  R6
    POP  LR
    RET

; emit_lbl_name(R1 = id) -> "_L<id>"
emit_lbl_name:
    PUSH LR
    PUSH R6
    MOV  R6, R1
    LA   R1, s_lbl_pre
    CALL emit_str
    MOV  R1, R6
    CALL emit_num
    POP  R6
    POP  LR
    RET

; emit_lbl_def(R1 = id) -> "_L<id>:\n"
emit_lbl_def:
    PUSH LR
    CALL emit_lbl_name
    LA   R1, s_colon_nl
    CALL emit_str
    POP  LR
    RET

; new_lbl() -> R1 = next unique label id
new_lbl:
    LDW  R1, R11, ST_LBL_ID
    ADDI R2, R1, 1
    STW  R2, R11, ST_LBL_ID
    RET

; =============================================================================
; Error Reporting: fatal(R1 = msg_ptr) -> prints line + msg + tok to DBG_OUT & exits
; =============================================================================
dbg_str:
    LDBU R2, R1, 0
    BEQ  R2, R0, dbg_ret
    STW  R2, R10, 4         ; MMIO_DBG_OUT
    ADDI R1, R1, 1
    JMP  dbg_str
dbg_ret:
    RET

dbg_num:
    PUSH LR
    PUSH R6
    PUSH R7
    MOV  R6, R1
    LI   R7, 0
    LI   R3, 10
dn_div:
    UMOD R2, R6, R3
    UDIV R6, R6, R3
    ADDI R2, R2, 48
    PUSH R2
    ADDI R7, R7, 1
    BNE  R6, R0, dn_div
dn_prt:
    POP  R1
    STW  R1, R10, 4
    ADDI R7, R7, -1
    BNE  R7, R0, dn_prt
    POP  R7
    POP  R6
    POP  LR
    RET

fatal:
    PUSH R1
    LA   R1, s_err_pre
    CALL dbg_str
    LDW  R1, R11, ST_LINE
    CALL dbg_num
    LA   R1, s_err_mid
    CALL dbg_str
    POP  R1
    CALL dbg_str
    LA   R1, s_err_tok
    CALL dbg_str
    MOV  R1, R12
    CALL dbg_str
    LI   R1, 10
    STW  R1, R10, 4
    LI   R1, 1
    STW  R1, R10, 44        ; MMIO_EXIT
    HALT

; expect(R1 = expected token)
expect:
    PUSH LR
    LDW  R2, R11, ST_TOK
    BEQ  R2, R1, exp_ok
    LA   R1, s_err_exp
    JMP  fatal
exp_ok:
    CALL next_tok
    POP  LR
    RET

; =============================================================================
; String Helpers
; =============================================================================
; str_eq(R1 = s1, R2 = s2) -> R1 = 1 if equal else 0
str_eq:
    LDBU R3, R1, 0
    LDBU R4, R2, 0
    BNE  R3, R4, seq_no
    BEQ  R3, R0, seq_yes
    ADDI R1, R1, 1
    ADDI R2, R2, 1
    JMP  str_eq
seq_yes:
    LI   R1, 1
    RET
seq_no:
    LI   R1, 0
    RET

; str_cpy(R1 = dst, R2 = src)
str_cpy:
    LDBU R3, R2, 0
    STB  R3, R1, 0
    BEQ  R3, R0, sc_done
    ADDI R1, R1, 1
    ADDI R2, R2, 1
    JMP  str_cpy
sc_done:
    RET

; is_alpha(R1 = c) -> R1 = 1/0 (A-Z, a-z, _)
is_alpha:
    LI   R2, 95             ; '_'
    BEQ  R1, R2, ia_yes
    LI   R2, 65             ; 'A'
    BLT  R1, R2, ia_no
    LI   R2, 91             ; 'Z'+1
    BLT  R1, R2, ia_yes
    LI   R2, 97             ; 'a'
    BLT  R1, R2, ia_no
    LI   R2, 123            ; 'z'+1
    BLT  R1, R2, ia_yes
ia_no:
    LI   R1, 0
    RET
ia_yes:
    LI   R1, 1
    RET

; is_digit(R1 = c) -> R1 = 1/0
is_digit:
    LI   R2, 48
    BLT  R1, R2, id_no
    LI   R2, 58
    BLT  R1, R2, id_yes
id_no:
    LI   R1, 0
    RET
id_yes:
    LI   R1, 1
    RET

; is_alnum(R1 = c) -> R1 = 1/0
is_alnum:
    PUSH LR
    PUSH R1
    CALL is_alpha
    BNE  R1, R0, ian_yes
    POP  R1
    CALL is_digit
    POP  LR
    RET
ian_yes:
    POP  R2
    LI   R1, 1
    POP  LR
    RET

; =============================================================================
; Lexer: next_tok() -> updates ST_TOK, ST_TOK_VAL, TOK_STR (R12)
; =============================================================================
next_tok:
    PUSH LR
    PUSH R6
    PUSH R7
    LDW  R6, R11, ST_SRC_P

nt_skip:
    LDBU R1, R6, 0
    BEQ  R1, R0, nt_eof
    ; whitespace?
    LI   R2, 33
    BGE  R1, R2, nt_chk_cmt
    LI   R2, 10             ; '\n'
    BNE  R1, R2, nt_ws_inc
    LDW  R3, R11, ST_LINE
    ADDI R3, R3, 1
    STW  R3, R11, ST_LINE
nt_ws_inc:
    ADDI R6, R6, 1
    JMP  nt_skip

nt_chk_cmt:
    ; Check '//' or '/*'
    LI   R2, 47             ; '/'
    BNE  R1, R2, nt_body
    LDBU R2, R6, 1
    LI   R3, 47             ; '/'
    BNE  R2, R3, nt_chk_blk
    ADDI R6, R6, 2
nt_line_cmt:
    LDBU R1, R6, 0
    BEQ  R1, R0, nt_eof
    LI   R2, 10
    BEQ  R1, R2, nt_skip
    ADDI R6, R6, 1
    JMP  nt_line_cmt
nt_chk_blk:
    LI   R3, 42             ; '*'
    BNE  R2, R3, nt_body
    ADDI R6, R6, 2
nt_blk_cmt:
    LDBU R1, R6, 0
    BEQ  R1, R0, nt_eof
    LI   R2, 10
    BNE  R1, R2, nt_blk_chk_end
    LDW  R3, R11, ST_LINE
    ADDI R3, R3, 1
    STW  R3, R11, ST_LINE
nt_blk_chk_end:
    LI   R2, 42             ; '*'
    BNE  R1, R2, nt_blk_inc
    LDBU R2, R6, 1
    LI   R3, 47             ; '/'
    BNE  R2, R3, nt_blk_inc
    ADDI R6, R6, 2
    JMP  nt_skip
nt_blk_inc:
    ADDI R6, R6, 1
    JMP  nt_blk_cmt

nt_eof:
    STW  R6, R11, ST_SRC_P
    STW  R0, R11, ST_TOK
    STB  R0, R12, 0
    JMP  nt_ret

nt_body:
    ; Check identifier / keyword
    MOV  R7, R1             ; save c0
    CALL is_alpha
    BEQ  R1, R0, nt_chk_num
    LI   R7, 0              ; len = 0
nt_id_loop:
    LDBU R1, R6, 0
    CALL is_alnum
    BEQ  R1, R0, nt_id_done
    LDBU R1, R6, 0
    ADD  R2, R12, R7
    STB  R1, R2, 0
    ADDI R7, R7, 1
    ADDI R6, R6, 1
    JMP  nt_id_loop
nt_id_done:
    ADD  R2, R12, R7
    STB  R0, R2, 0
    STW  R6, R11, ST_SRC_P
    ; Check keyword table
    LA   R6, keyword_table
nt_kw_loop:
    LDW  R2, R6, 0          ; kw string ptr
    BEQ  R2, R0, nt_is_ident
    MOV  R1, R12
    CALL str_eq
    BNE  R1, R0, nt_kw_hit
    ADDI R6, R6, 8
    JMP  nt_kw_loop
nt_kw_hit:
    LDW  R1, R6, 4          ; token code
    STW  R1, R11, ST_TOK
    JMP  nt_ret
nt_is_ident:
    LI   R1, TK_IDENT
    STW  R1, R11, ST_TOK
    JMP  nt_ret

nt_chk_num:
    MOV  R1, R7
    CALL is_digit
    BEQ  R1, R0, nt_chk_chr
    ; Check 0x hex
    LI   R2, 48             ; '0'
    BNE  R7, R2, nt_dec
    LDBU R2, R6, 1
    LI   R3, 120            ; 'x'
    BEQ  R2, R3, nt_hex
    LI   R3, 88             ; 'X'
    BNE  R2, R3, nt_dec
nt_hex:
    ADDI R6, R6, 2
    LI   R7, 0              ; val = 0
nt_hex_loop:
    LDBU R1, R6, 0
    LI   R2, 48
    BLT  R1, R2, nt_num_done
    LI   R2, 58
    BLT  R1, R2, nt_hd
    LI   R2, 65
    BLT  R1, R2, nt_num_done
    LI   R2, 71
    BLT  R1, R2, nt_hu
    LI   R2, 97
    BLT  R1, R2, nt_num_done
    LI   R2, 103
    BGE  R1, R2, nt_num_done
    ADDI R1, R1, -87
    JMP  nt_hadd
nt_hd:
    ADDI R1, R1, -48
    JMP  nt_hadd
nt_hu:
    ADDI R1, R1, -55
nt_hadd:
    SHLI R7, R7, 4
    OR   R7, R7, R1
    ADDI R6, R6, 1
    JMP  nt_hex_loop

nt_dec:
    LI   R7, 0
nt_dec_loop:
    LDBU R1, R6, 0
    CALL is_digit
    BEQ  R1, R0, nt_num_done
    LDBU R1, R6, 0
    LI   R2, 10
    MUL  R7, R7, R2
    ADDI R1, R1, -48
    ADD  R7, R7, R1
    ADDI R6, R6, 1
    JMP  nt_dec_loop

nt_num_done:
    STW  R6, R11, ST_SRC_P
    LI   R1, TK_NUM
    STW  R1, R11, ST_TOK
    STW  R7, R11, ST_TOK_VAL
    JMP  nt_ret

nt_chk_chr:
    ; Char literal 'x' -> TK_NUM
    LI   R2, 39             ; '\''
    BNE  R7, R2, nt_chk_str
    ADDI R6, R6, 1
    LDBU R1, R6, 0
    ADDI R6, R6, 1
    LI   R2, 92             ; '\\'
    BNE  R1, R2, nt_chr_close
    LDBU R2, R6, 0
    ADDI R6, R6, 1
    LI   R3, 110            ; 'n'
    BNE  R2, R3, nt_ce_t
    LI   R1, 10
    JMP  nt_chr_close
nt_ce_t:
    LI   R3, 116            ; 't'
    BNE  R2, R3, nt_ce_0
    LI   R1, 9
    JMP  nt_chr_close
nt_ce_0:
    LI   R3, 48             ; '0'
    BNE  R2, R3, nt_ce_lit
    LI   R1, 0
    JMP  nt_chr_close
nt_ce_lit:
    MOV  R1, R2
nt_chr_close:
    LDBU R2, R6, 0
    LI   R3, 39
    BNE  R2, R3, nt_chr_fin
    ADDI R6, R6, 1
nt_chr_fin:
    STW  R6, R11, ST_SRC_P
    LI   R2, TK_NUM
    STW  R2, R11, ST_TOK
    STW  R1, R11, ST_TOK_VAL
    JMP  nt_ret

nt_chk_str:
    ; String literal "..." -> copy raw content (preserving escapes for zsasm .strz!) into TOK_STR
    LI   R2, 34             ; '"'
    BNE  R7, R2, nt_ops
    ADDI R6, R6, 1
    LI   R7, 0
nt_str_loop:
    LDBU R1, R6, 0
    BEQ  R1, R0, nt_str_end
    LI   R2, 34             ; '"'
    BEQ  R1, R2, nt_str_close
    ADD  R3, R12, R7
    STB  R1, R3, 0
    ADDI R7, R7, 1
    ADDI R6, R6, 1
    LI   R2, 92             ; '\\' -> copy escaped char too
    BNE  R1, R2, nt_str_loop
    LDBU R1, R6, 0
    BEQ  R1, R0, nt_str_end
    ADD  R3, R12, R7
    STB  R1, R3, 0
    ADDI R7, R7, 1
    ADDI R6, R6, 1
    JMP  nt_str_loop
nt_str_close:
    ADDI R6, R6, 1
nt_str_end:
    ADD  R3, R12, R7
    STB  R0, R3, 0
    STW  R6, R11, ST_SRC_P
    LI   R1, TK_STR
    STW  R1, R11, ST_TOK
    JMP  nt_ret

nt_ops:
    ; Store single char in TOK_STR for error messages
    STB  R7, R12, 0
    STB  R0, R12, 1
    LDBU R2, R6, 1          ; lookahead char
    ADDI R6, R6, 1

    ; == != <= >= << >> >>> && || += -=
    LI   R3, 61             ; '='
    BNE  R7, R3, nt_op_bang
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LI   R7, TK_EQ
    JMP  nt_op_single

nt_op_bang:
    LI   R3, 33             ; '!'
    BNE  R7, R3, nt_op_lt
    LI   R3, 61             ; '='
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LI   R7, TK_NE
    JMP  nt_op_single

nt_op_lt:
    LI   R3, 60             ; '<'
    BNE  R7, R3, nt_op_gt
    LI   R3, 61             ; '='
    BNE  R2, R3, nt_op_shl
    ADDI R6, R6, 1
    LI   R7, TK_LE
    JMP  nt_op_single
nt_op_shl:
    LI   R3, 60             ; '<'
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LI   R7, TK_SHL
    JMP  nt_op_single

nt_op_gt:
    LI   R3, 62             ; '>'
    BNE  R7, R3, nt_op_amp
    LI   R3, 61             ; '='
    BNE  R2, R3, nt_op_shr
    ADDI R6, R6, 1
    LI   R7, TK_GE
    JMP  nt_op_single
nt_op_shr:
    LI   R3, 62             ; '>'
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LDBU R2, R6, 0          ; check 3rd '>' for >>>
    BNE  R2, R3, nt_op_sar
    ADDI R6, R6, 1
    LI   R7, TK_SHR
    JMP  nt_op_single
nt_op_sar:
    LI   R7, TK_SAR
    JMP  nt_op_single

nt_op_amp:
    LI   R3, 38             ; '&'
    BNE  R7, R3, nt_op_bar
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LI   R7, TK_ANDAND
    JMP  nt_op_single

nt_op_bar:
    LI   R3, 124            ; '|'
    BNE  R7, R3, nt_op_plus
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LI   R7, TK_OROR
    JMP  nt_op_single

nt_op_plus:
    LI   R3, 43             ; '+'
    BNE  R7, R3, nt_op_minus
    LI   R3, 61             ; '='
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LI   R7, TK_PLUSEQ
    JMP  nt_op_single

nt_op_minus:
    LI   R3, 45             ; '-'
    BNE  R7, R3, nt_op_single
    LI   R3, 61             ; '='
    BNE  R2, R3, nt_op_single
    ADDI R6, R6, 1
    LI   R7, TK_MINUSEQ

nt_op_single:
    STW  R6, R11, ST_SRC_P
    STW  R7, R11, ST_TOK

nt_ret:
    POP  R7
    POP  R6
    POP  LR
    RET

; =============================================================================
; Symbol Tables (GSYM & LSYM)
; Entry layout (40 bytes): [0..31] name, [32] kind, [36] val/offset
; =============================================================================
; gsym_add(R1 = name, R2 = kind, R3 = val)
gsym_add:
    PUSH LR
    PUSH R6
    LDW  R4, R11, ST_GSYM_N
    LI   R5, 40
    MUL  R5, R4, R5
    LI   R6, GSYM_BASE
    ADD  R6, R6, R5
    STW  R2, R6, 32
    STW  R3, R6, 36
    MOV  R2, R1
    MOV  R1, R6
    CALL str_cpy
    LDW  R4, R11, ST_GSYM_N
    ADDI R4, R4, 1
    STW  R4, R11, ST_GSYM_N
    POP  R6
    POP  LR
    RET

; gsym_find(R1 = name) -> R1 = entry ptr (0 if not found)
gsym_find:
    PUSH LR
    PUSH R6
    PUSH R7
    PUSH R8
    MOV  R6, R1
    LI   R7, GSYM_BASE
    LDW  R8, R11, ST_GSYM_N
gf_loop:
    BEQ  R8, R0, gf_miss
    MOV  R1, R7
    MOV  R2, R6
    CALL str_eq
    BNE  R1, R0, gf_hit
    ADDI R7, R7, 40
    ADDI R8, R8, -1
    JMP  gf_loop
gf_hit:
    MOV  R1, R7
    JMP  gf_ret
gf_miss:
    LI   R1, 0
gf_ret:
    POP  R8
    POP  R7
    POP  R6
    POP  LR
    RET

; lsym_add(R1 = name, R2 = fp_offset)
lsym_add:
    PUSH LR
    PUSH R6
    LDW  R4, R11, ST_LSYM_N
    LI   R5, 40
    MUL  R5, R4, R5
    LI   R6, LSYM_BASE
    ADD  R6, R6, R5
    LI   R3, 1
    STW  R3, R6, 32
    STW  R2, R6, 36
    MOV  R2, R1
    MOV  R1, R6
    CALL str_cpy
    LDW  R4, R11, ST_LSYM_N
    ADDI R4, R4, 1
    STW  R4, R11, ST_LSYM_N
    POP  R6
    POP  LR
    RET

; lsym_find(R1 = name) -> R1 = entry ptr (0 if not found)
lsym_find:
    PUSH LR
    PUSH R6
    PUSH R7
    PUSH R8
    MOV  R6, R1
    LI   R7, LSYM_BASE
    LDW  R8, R11, ST_LSYM_N
lf_loop:
    BEQ  R8, R0, lf_miss
    MOV  R1, R7
    MOV  R2, R6
    CALL str_eq
    BNE  R1, R0, lf_hit
    ADDI R7, R7, 40
    ADDI R8, R8, -1
    JMP  lf_loop
lf_hit:
    MOV  R1, R7
    JMP  lf_ret
lf_miss:
    LI   R1, 0
lf_ret:
    POP  R8
    POP  R7
    POP  R6
    POP  LR
    RET

; =============================================================================
; Parse constant integer (supports optional '-' and previously defined consts)
; parse_const_val() -> R1 = value
; =============================================================================
parse_const_val:
    PUSH LR
    PUSH R6
    LI   R6, 0              ; neg = 0
    LDW  R1, R11, ST_TOK
    LI   R2, 45             ; '-'
    BNE  R1, R2, pcv_atom
    LI   R6, 1
    CALL next_tok
pcv_atom:
    LDW  R1, R11, ST_TOK
    LI   R2, TK_NUM
    BNE  R1, R2, pcv_id
    LDW  R1, R11, ST_TOK_VAL
    PUSH R1
    CALL next_tok
    POP  R1
    JMP  pcv_sign
pcv_id:
    LI   R2, TK_IDENT
    BEQ  R1, R2, pcv_lookup
    LA   R1, s_err_const
    JMP  fatal
pcv_lookup:
    MOV  R1, R12
    CALL gsym_find
    BNE  R1, R0, pcv_chk_k
    LA   R1, s_err_const
    JMP  fatal
pcv_chk_k:
    LDW  R2, R1, 32
    LI   R3, GK_CONST
    BEQ  R2, R3, pcv_ok
    LA   R1, s_err_const
    JMP  fatal
pcv_ok:
    LDW  R1, R1, 36
    PUSH R1
    CALL next_tok
    POP  R1
pcv_sign:
    BEQ  R6, R0, pcv_ret
    SUB  R1, R0, R1
pcv_ret:
    POP  R6
    POP  LR
    RET

; =============================================================================
; Top-Level Program Parser
; =============================================================================
parse_program:
    PUSH LR
pp_loop:
    LDW  R1, R11, ST_TOK
    BEQ  R1, R0, pp_done
    LI   R2, TK_CONST
    BEQ  R1, R2, pp_const
    LI   R2, TK_VAR
    BEQ  R1, R2, pp_gvar
    LI   R2, TK_BYTE
    BEQ  R1, R2, pp_gbyte
    LI   R2, TK_TABLE
    BEQ  R1, R2, pp_table
    LI   R2, TK_BYTES
    BEQ  R1, R2, pp_bytes
    LI   R2, TK_FUNC
    BEQ  R1, R2, pp_func
    LA   R1, s_err_top
    JMP  fatal

pp_const:
    CALL parse_const_decl
    JMP  pp_loop
pp_gvar:
    CALL parse_gvar_decl
    JMP  pp_loop
pp_gbyte:
    CALL parse_gbyte_decl
    JMP  pp_loop
pp_table:
    LI   R1, 0              ; word table
    CALL parse_table_decl
    JMP  pp_loop
pp_bytes:
    LI   R1, 1              ; byte table
    CALL parse_table_decl
    JMP  pp_loop
pp_func:
    CALL parse_func_decl
    JMP  pp_loop

pp_done:
    POP  LR
    RET

; const NAME = val;
parse_const_decl:
    PUSH LR
    ADDI SP, SP, -40        ; local name copy at [SP+0]
    CALL next_tok           ; skip 'const'
    LDW  R1, R11, ST_TOK
    LI   R2, TK_IDENT
    BEQ  R1, R2, pcd_ok
    LA   R1, s_err_id
    JMP  fatal
pcd_ok:
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok
    LI   R1, 61             ; '='
    CALL expect
    CALL parse_const_val
    MOV  R3, R1             ; val
    MOV  R1, SP             ; name
    LI   R2, GK_CONST
    CALL gsym_add
    LI   R1, 59             ; ';'
    CALL expect
    ADDI SP, SP, 40
    POP  LR
    RET

; var name; | var name = val; | var name[N];
parse_gvar_decl:
    PUSH LR
    PUSH R6
    ADDI SP, SP, -40
    CALL next_tok           ; skip 'var'
    LDW  R1, R11, ST_TOK
    LI   R2, TK_IDENT
    BEQ  R1, R2, pgv_ok
    LA   R1, s_err_id
    JMP  fatal
pgv_ok:
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok

    ; Switch output to DATA_BUF
    LI   R1, 1
    STW  R1, R11, ST_OUT_MODE
    LA   R1, s_algn
    CALL emit_str
    LA   R1, s_g_pre
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    LA   R1, s_colon_nl
    CALL emit_str

    LDW  R1, R11, ST_TOK
    LI   R2, 91             ; '[' -> int array
    BEQ  R1, R2, pgv_arr
    LI   R2, 61             ; '=' -> initialized scalar
    BEQ  R1, R2, pgv_init
    ; uninitialized scalar = 0
    MOV  R1, SP
    LI   R2, GK_VAR
    LI   R3, 0
    CALL gsym_add
    LA   R1, s_word_0
    CALL emit_str
    JMP  pgv_end

pgv_init:
    CALL next_tok
    CALL parse_const_val
    MOV  R6, R1
    MOV  R1, SP
    LI   R2, GK_VAR
    LI   R3, 0
    CALL gsym_add
    LA   R1, s_word_sp
    CALL emit_str
    MOV  R1, R6
    CALL emit_num
    CALL emit_nl
    JMP  pgv_end

pgv_arr:
    CALL next_tok           ; skip '['
    CALL parse_const_val    ; N elements
    MOV  R6, R1
    LI   R1, 93             ; ']'
    CALL expect
    MOV  R1, SP
    LI   R2, GK_IARR
    LI   R3, 0
    CALL gsym_add
    LA   R1, s_zero_sp
    CALL emit_str
    SHLI R1, R6, 2          ; N * 4 bytes
    CALL emit_num
    CALL emit_nl

pgv_end:
    STW  R0, R11, ST_OUT_MODE
    LI   R1, 59             ; ';'
    CALL expect
    ADDI SP, SP, 40
    POP  R6
    POP  LR
    RET

; byte name[N];
parse_gbyte_decl:
    PUSH LR
    PUSH R6
    ADDI SP, SP, -40
    CALL next_tok           ; skip 'byte'
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok
    LI   R1, 91             ; '['
    CALL expect
    CALL parse_const_val
    MOV  R6, R1
    LI   R1, 93             ; ']'
    CALL expect
    MOV  R1, SP
    LI   R2, GK_BARR
    LI   R3, 0
    CALL gsym_add
    LI   R1, 1
    STW  R1, R11, ST_OUT_MODE
    LA   R1, s_g_pre
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    LA   R1, s_colon_nl
    CALL emit_str
    LA   R1, s_zero_sp
    CALL emit_str
    MOV  R1, R6
    CALL emit_num
    CALL emit_nl
    STW  R0, R11, ST_OUT_MODE
    LI   R1, 59             ; ';'
    CALL expect
    ADDI SP, SP, 40
    POP  R6
    POP  LR
    RET

; table/bytes name = { v0, v1, ... };
; R1 = 0 for word table, 1 for byte table
parse_table_decl:
    PUSH LR
    PUSH R6
    PUSH R7
    MOV  R6, R1             ; is_byte
    ADDI SP, SP, -40
    CALL next_tok           ; skip 'table'/'bytes'
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok
    LI   R1, 61             ; '='
    CALL expect
    LI   R1, 123            ; '{'
    CALL expect

    MOV  R1, SP
    LI   R2, GK_IARR
    BEQ  R6, R0, ptd_add
    LI   R2, GK_BARR
ptd_add:
    LI   R3, 0
    CALL gsym_add

    LI   R1, 1
    STW  R1, R11, ST_OUT_MODE
    LA   R1, s_algn
    CALL emit_str
    LA   R1, s_g_pre
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    LA   R1, s_colon_nl
    CALL emit_str

ptd_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, 125            ; '}'
    BEQ  R1, R2, ptd_close
    CALL parse_const_val
    MOV  R7, R1
    BNE  R6, R0, ptd_b
    LA   R1, s_word_sp
    JMP  ptd_emit
ptd_b:
    LA   R1, s_byte_sp
ptd_emit:
    CALL emit_str
    MOV  R1, R7
    CALL emit_num
    CALL emit_nl
    LDW  R1, R11, ST_TOK
    LI   R2, 44             ; ','
    BNE  R1, R2, ptd_loop
    CALL next_tok
    JMP  ptd_loop

ptd_close:
    CALL next_tok           ; skip '}'
    STW  R0, R11, ST_OUT_MODE
    LI   R1, 59             ; ';'
    CALL expect
    ADDI SP, SP, 40
    POP  R7
    POP  R6
    POP  LR
    RET

; =============================================================================
; Function Declaration: func name(p0, p1, ...) { body }
; =============================================================================
parse_func_decl:
    PUSH LR
    PUSH R6
    PUSH R7
    PUSH R8
    ADDI SP, SP, -40        ; function name at [SP+0]
    CALL next_tok           ; skip 'func'
    LDW  R1, R11, ST_TOK
    LI   R2, TK_IDENT
    BEQ  R1, R2, pfd_ok
    LA   R1, s_err_id
    JMP  fatal
pfd_ok:
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok
    LI   R1, 40             ; '('
    CALL expect

    ; Collect param names into PARAMS_BUF (32B stride)
    LI   R6, 0              ; param_count = 0
pfd_ploop:
    LDW  R1, R11, ST_TOK
    LI   R2, 41             ; ')'
    BEQ  R1, R2, pfd_pdone
    LI   R2, TK_IDENT
    BEQ  R1, R2, pfd_pok
    LA   R1, s_err_id
    JMP  fatal
pfd_pok:
    LI   R1, PARAMS_BUF
    SHLI R2, R6, 5          ; * 32
    ADD  R1, R1, R2
    MOV  R2, R12
    CALL str_cpy
    ADDI R6, R6, 1
    CALL next_tok
    LDW  R1, R11, ST_TOK
    LI   R2, 44             ; ','
    BNE  R1, R2, pfd_ploop
    CALL next_tok
    JMP  pfd_ploop

pfd_pdone:
    CALL next_tok           ; skip ')'

    ; Reset local symbol table and register params with FP+8+(n-1-i)*4
    STW  R0, R11, ST_LSYM_N
    LI   R1, -4
    STW  R1, R11, ST_LOC_OFF
    LI   R7, 0              ; i = 0
pfd_regp:
    BGE  R7, R6, pfd_prolog
    LI   R1, PARAMS_BUF
    SHLI R2, R7, 5
    ADD  R1, R1, R2         ; name
    SUB  R2, R6, R7         ; n - i
    ADDI R2, R2, -1         ; n - 1 - i
    SHLI R2, R2, 2          ; * 4
    ADDI R2, R2, 8          ; + 8
    CALL lsym_add
    ADDI R7, R7, 1
    JMP  pfd_regp

pfd_prolog:
    ; Emit function label & prologue
    LA   R1, s_f_pre
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    LA   R1, s_colon_nl
    CALL emit_str
    LA   R1, s_prolog
    CALL emit_str

    ; Parse body block '{ ... }'
    CALL parse_block

    ; Emit implicit epilogue (return 0)
    LA   R1, s_epilog0
    CALL emit_str

    ADDI SP, SP, 40
    POP  R8
    POP  R7
    POP  R6
    POP  LR
    RET

; =============================================================================
; Block & Statement Parsers
; =============================================================================
parse_block:
    PUSH LR
    LI   R1, 123            ; '{'
    CALL expect
pb_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, 125            ; '}'
    BEQ  R1, R2, pb_done
    BEQ  R1, R0, pb_eof
    CALL parse_stmt
    JMP  pb_loop
pb_eof:
    LA   R1, s_err_eof
    JMP  fatal
pb_done:
    CALL next_tok           ; skip '}'
    POP  LR
    RET

parse_stmt:
    PUSH LR
    LDW  R1, R11, ST_TOK
    LI   R2, 123            ; '{'
    BEQ  R1, R2, ps_blk
    LI   R2, TK_VAR
    BEQ  R1, R2, ps_var
    LI   R2, TK_IF
    BEQ  R1, R2, ps_if
    LI   R2, TK_WHILE
    BEQ  R1, R2, ps_while
    LI   R2, TK_FOR
    BEQ  R1, R2, ps_for
    LI   R2, TK_RETURN
    BEQ  R1, R2, ps_return
    LI   R2, TK_BREAK
    BEQ  R1, R2, ps_break
    LI   R2, TK_CONTINUE
    BEQ  R1, R2, ps_cont
    LI   R2, 59             ; empty ';'
    BEQ  R1, R2, ps_empty
    ; Simple assignment or call statement followed by ';'
    CALL parse_simple_stmt
    LI   R1, 59             ; ';'
    CALL expect
    POP  LR
    RET

ps_blk:
    CALL parse_block
    POP  LR
    RET
ps_empty:
    CALL next_tok
    POP  LR
    RET
ps_var:
    CALL parse_local_var
    POP  LR
    RET
ps_if:
    CALL parse_if
    POP  LR
    RET
ps_while:
    CALL parse_while
    POP  LR
    RET
ps_for:
    CALL parse_for
    POP  LR
    RET
ps_return:
    CALL parse_return
    POP  LR
    RET
ps_break:
    CALL next_tok
    LDW  R1, R11, ST_LOOP_SP
    BEQ  R1, R0, ps_brk_err
    ADDI R1, R1, -1
    SHLI R1, R1, 2
    LI   R2, LOOP_BRK
    ADD  R2, R2, R1
    LDW  R1, R2, 0
    PUSH R1
    LA   R1, s_jmp_sp
    CALL emit_str
    POP  R1
    CALL emit_lbl_name
    CALL emit_nl
    LI   R1, 59
    CALL expect
    POP  LR
    RET
ps_brk_err:
    LA   R1, s_err_loop
    JMP  fatal

ps_cont:
    CALL next_tok
    LDW  R1, R11, ST_LOOP_SP
    BEQ  R1, R0, ps_brk_err
    ADDI R1, R1, -1
    SHLI R1, R1, 2
    LI   R2, LOOP_CNT
    ADD  R2, R2, R1
    LDW  R1, R2, 0
    PUSH R1
    LA   R1, s_jmp_sp
    CALL emit_str
    POP  R1
    CALL emit_lbl_name
    CALL emit_nl
    LI   R1, 59
    CALL expect
    POP  LR
    RET

; var x; | var x = expr; | var a, b = 1;
parse_local_var:
    PUSH LR
    ADDI SP, SP, -40
    CALL next_tok           ; skip 'var'
plv_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, TK_IDENT
    BEQ  R1, R2, plv_ok
    LA   R1, s_err_id
    JMP  fatal
plv_ok:
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok
    ; Allocate local slot at ST_LOC_OFF
    LDW  R2, R11, ST_LOC_OFF
    ADDI R3, R2, -4
    STW  R3, R11, ST_LOC_OFF
    MOV  R1, SP
    CALL lsym_add
    ; Initializer?
    LDW  R1, R11, ST_TOK
    LI   R2, 61             ; '='
    BNE  R1, R2, plv_noinit
    CALL next_tok
    CALL parse_expr
    LA   R1, s_push_r1
    CALL emit_str
    JMP  plv_more
plv_noinit:
    LA   R1, s_push_r0
    CALL emit_str
plv_more:
    LDW  R1, R11, ST_TOK
    LI   R2, 44             ; ','
    BNE  R1, R2, plv_end
    CALL next_tok
    JMP  plv_loop
plv_end:
    LI   R1, 59             ; ';'
    CALL expect
    ADDI SP, SP, 40
    POP  LR
    RET

; if (cond) stmt [else stmt]
parse_if:
    PUSH LR
    PUSH R6
    PUSH R7
    CALL next_tok           ; skip 'if'
    LI   R1, 40             ; '('
    CALL expect
    CALL parse_expr
    LI   R1, 41             ; ')'
    CALL expect
    CALL new_lbl
    MOV  R6, R1             ; L_else
    LA   R1, s_beq_r1_r0
    CALL emit_str
    MOV  R1, R6
    CALL emit_lbl_name
    CALL emit_nl
    CALL parse_stmt
    LDW  R1, R11, ST_TOK
    LI   R2, TK_ELSE
    BNE  R1, R2, pif_noelse
    CALL next_tok
    CALL new_lbl
    MOV  R7, R1             ; L_end
    LA   R1, s_jmp_sp
    CALL emit_str
    MOV  R1, R7
    CALL emit_lbl_name
    CALL emit_nl
    MOV  R1, R6
    CALL emit_lbl_def
    CALL parse_stmt
    MOV  R1, R7
    CALL emit_lbl_def
    JMP  pif_done
pif_noelse:
    MOV  R1, R6
    CALL emit_lbl_def
pif_done:
    POP  R7
    POP  R6
    POP  LR
    RET

; while (cond) stmt
parse_while:
    PUSH LR
    PUSH R6
    PUSH R7
    CALL next_tok           ; skip 'while'
    CALL new_lbl
    MOV  R6, R1             ; L_top (continue)
    CALL new_lbl
    MOV  R7, R1             ; L_end (break)

    ; Push loop labels
    LDW  R2, R11, ST_LOOP_SP
    SHLI R3, R2, 2
    LI   R4, LOOP_BRK
    ADD  R4, R4, R3
    STW  R7, R4, 0
    LI   R4, LOOP_CNT
    ADD  R4, R4, R3
    STW  R6, R4, 0
    ADDI R2, R2, 1
    STW  R2, R11, ST_LOOP_SP

    MOV  R1, R6
    CALL emit_lbl_def
    LI   R1, 40             ; '('
    CALL expect
    CALL parse_expr
    LI   R1, 41             ; ')'
    CALL expect
    LA   R1, s_beq_r1_r0
    CALL emit_str
    MOV  R1, R7
    CALL emit_lbl_name
    CALL emit_nl
    CALL parse_stmt
    LA   R1, s_jmp_sp
    CALL emit_str
    MOV  R1, R6
    CALL emit_lbl_name
    CALL emit_nl
    MOV  R1, R7
    CALL emit_lbl_def

    LDW  R2, R11, ST_LOOP_SP
    ADDI R2, R2, -1
    STW  R2, R11, ST_LOOP_SP
    POP  R7
    POP  R6
    POP  LR
    RET

; for (init; cond; step) stmt
parse_for:
    PUSH LR
    PUSH R6
    PUSH R7
    PUSH R8
    PUSH R9
    CALL next_tok           ; skip 'for'
    LI   R1, 40             ; '('
    CALL expect

    ; init (optional)
    LDW  R1, R11, ST_TOK
    LI   R2, 59             ; ';'
    BEQ  R1, R2, pf_init_end
    CALL parse_simple_stmt
pf_init_end:
    LI   R1, 59
    CALL expect

    CALL new_lbl
    MOV  R6, R1             ; L_cond
    CALL new_lbl
    MOV  R7, R1             ; L_step (continue)
    CALL new_lbl
    MOV  R8, R1             ; L_body
    CALL new_lbl
    MOV  R9, R1             ; L_end (break)

    ; Push loop labels (break=R9, continue=R7)
    LDW  R2, R11, ST_LOOP_SP
    SHLI R3, R2, 2
    LI   R4, LOOP_BRK
    ADD  R4, R4, R3
    STW  R9, R4, 0
    LI   R4, LOOP_CNT
    ADD  R4, R4, R3
    STW  R7, R4, 0
    ADDI R2, R2, 1
    STW  R2, R11, ST_LOOP_SP

    ; L_cond:
    MOV  R1, R6
    CALL emit_lbl_def
    LDW  R1, R11, ST_TOK
    LI   R2, 59             ; ';' (empty cond = true)
    BEQ  R1, R2, pf_cond_end
    CALL parse_expr
    LA   R1, s_beq_r1_r0
    CALL emit_str
    MOV  R1, R9
    CALL emit_lbl_name
    CALL emit_nl
pf_cond_end:
    LI   R1, 59
    CALL expect
    LA   R1, s_jmp_sp
    CALL emit_str
    MOV  R1, R8             ; JMP L_body
    CALL emit_lbl_name
    CALL emit_nl

    ; L_step:
    MOV  R1, R7
    CALL emit_lbl_def
    LDW  R1, R11, ST_TOK
    LI   R2, 41             ; ')'
    BEQ  R1, R2, pf_step_end
    CALL parse_simple_stmt
pf_step_end:
    LI   R1, 41
    CALL expect
    LA   R1, s_jmp_sp
    CALL emit_str
    MOV  R1, R6             ; JMP L_cond
    CALL emit_lbl_name
    CALL emit_nl

    ; L_body:
    MOV  R1, R8
    CALL emit_lbl_def
    CALL parse_stmt
    LA   R1, s_jmp_sp
    CALL emit_str
    MOV  R1, R7             ; JMP L_step
    CALL emit_lbl_name
    CALL emit_nl

    ; L_end:
    MOV  R1, R9
    CALL emit_lbl_def

    LDW  R2, R11, ST_LOOP_SP
    ADDI R2, R2, -1
    STW  R2, R11, ST_LOOP_SP
    POP  R9
    POP  R8
    POP  R7
    POP  R6
    POP  LR
    RET

; return [expr];
parse_return:
    PUSH LR
    CALL next_tok           ; skip 'return'
    LDW  R1, R11, ST_TOK
    LI   R2, 59             ; ';'
    BEQ  R1, R2, prt_void
    CALL parse_expr
    LA   R1, s_epilog
    CALL emit_str
    LI   R1, 59
    CALL expect
    POP  LR
    RET
prt_void:
    LA   R1, s_epilog0
    CALL emit_str
    CALL next_tok
    POP  LR
    RET

; =============================================================================
; Simple Statement (without trailing ';'):
;   IDENT = / += / -= expr
;   IDENT[idx] = / += / -= expr
;   IDENT(args...)  (including intrinsics w32/w8/r32/r8)
; =============================================================================
parse_simple_stmt:
    PUSH LR
    PUSH R6
    PUSH R7
    PUSH R8
    ADDI SP, SP, -40        ; saved IDENT at [SP+0]

    LDW  R1, R11, ST_TOK
    LI   R2, TK_IDENT
    BEQ  R1, R2, pss_id
    ; fallback: general expression
    CALL parse_expr
    JMP  pss_done

pss_id:
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok

    LDW  R6, R11, ST_TOK
    LI   R2, 40             ; '(' -> function call!
    BEQ  R6, R2, pss_call
    LI   R2, 91             ; '[' -> indexed assignment!
    BEQ  R6, R2, pss_idx
    ; Must be '=', '+=', '-='
    LI   R2, 61
    BEQ  R6, R2, pss_assign
    LI   R2, TK_PLUSEQ
    BEQ  R6, R2, pss_assign
    LI   R2, TK_MINUSEQ
    BEQ  R6, R2, pss_assign
    LA   R1, s_err_stmt
    JMP  fatal

pss_call:
    MOV  R1, SP
    CALL parse_call_after_id
    JMP  pss_done

; Scalar assignment: IDENT (= | += | -=) expr
pss_assign:
    CALL next_tok           ; skip op (saved in R6)
    CALL parse_expr         ; R1 = rhs
    ; Lookup local first, then global
    MOV  R1, SP
    CALL lsym_find
    BEQ  R1, R0, pss_gassign
    LDW  R7, R1, 36         ; fp_off
    LI   R2, 61             ; '='
    BEQ  R6, R2, pss_lstore
    ; Load old local value into R2, combine with R1
    LA   R1, s_ldw_r2_fp
    CALL emit_str
    MOV  R1, R7
    CALL emit_num
    CALL emit_nl
    LI   R2, TK_PLUSEQ
    BEQ  R6, R2, pss_ladd
    LA   R1, s_sub_r1_r2_r1
    JMP  pss_lop
pss_ladd:
    LA   R1, s_add_r1_r2_r1
pss_lop:
    CALL emit_str
pss_lstore:
    LA   R1, s_stw_r1_fp
    CALL emit_str
    MOV  R1, R7
    CALL emit_num
    CALL emit_nl
    JMP  pss_done

pss_gassign:
    MOV  R1, SP
    CALL gsym_find
    BNE  R1, R0, pss_gok
    LA   R1, s_err_undef
    JMP  fatal
pss_gok:
    LA   R1, s_la_r2_g
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    CALL emit_nl
    LI   R2, 61             ; '='
    BEQ  R6, R2, pss_gstore
    LA   R1, s_ldw_r3_r2
    CALL emit_str
    LI   R2, TK_PLUSEQ
    BEQ  R6, R2, pss_gadd
    LA   R1, s_sub_r1_r3_r1
    JMP  pss_gop
pss_gadd:
    LA   R1, s_add_r1_r3_r1
pss_gop:
    CALL emit_str
pss_gstore:
    LA   R1, s_stw_r1_r2
    CALL emit_str
    JMP  pss_done

; Indexed assignment: IDENT[idx] (= | += | -=) expr
pss_idx:
    ; Determine base address & element width (R8: 1=byte, 4=word)
    LI   R8, 4              ; default word indexing
    MOV  R1, SP
    CALL lsym_find
    BEQ  R1, R0, pss_idx_g
    ; Local variable holds pointer -> load its value
    LDW  R7, R1, 36
    LA   R1, s_ldw_r1_fp
    CALL emit_str
    MOV  R1, R7
    CALL emit_num
    CALL emit_nl
    JMP  pss_idx_push
pss_idx_g:
    MOV  R1, SP
    CALL gsym_find
    BNE  R1, R0, pss_idx_gok
    LA   R1, s_err_undef
    JMP  fatal
pss_idx_gok:
    LDW  R7, R1, 32         ; kind
    LI   R2, GK_BARR
    BNE  R7, R2, pss_idx_chk_var
    LI   R8, 1              ; byte array!
    LA   R1, s_la_r1_g
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    CALL emit_nl
    JMP  pss_idx_push
pss_idx_chk_var:
    LI   R2, GK_VAR
    BNE  R7, R2, pss_idx_iarr
    ; global pointer variable -> load its value
    LA   R1, s_la_r1_g
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    CALL emit_nl
    LA   R1, s_ldw_r1_r1
    CALL emit_str
    JMP  pss_idx_push
pss_idx_iarr:
    LA   R1, s_la_r1_g
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    CALL emit_nl

pss_idx_push:
    LA   R1, s_push_r1      ; push base address
    CALL emit_str
    CALL next_tok           ; skip '['
    CALL parse_expr         ; R1 = index
    LI   R2, 93             ; ']'
    PUSH R1
    MOV  R1, R2
    CALL expect
    POP  R1
    LI   R2, 1
    BEQ  R8, R2, pss_idx_noscale
    LA   R1, s_shli_r1_2
    CALL emit_str
pss_idx_noscale:
    LA   R1, s_pop_r2_add_push ; POP R2; ADD R1, R2, R1; PUSH R1 (elem addr on stack)
    CALL emit_str

    LDW  R6, R11, ST_TOK    ; '=', '+=', '-='
    LI   R2, 61
    BEQ  R6, R2, pss_idx_rhs
    LI   R2, TK_PLUSEQ
    BEQ  R6, R2, pss_idx_rhs
    LI   R2, TK_MINUSEQ
    BEQ  R6, R2, pss_idx_rhs
    LA   R1, s_err_stmt
    JMP  fatal

pss_idx_rhs:
    CALL next_tok
    CALL parse_expr         ; R1 = rhs
    LA   R1, s_pop_r2       ; R2 = elem addr
    CALL emit_str
    LI   R2, 61
    BEQ  R6, R2, pss_idx_st
    ; compound += / -=
    LI   R2, 1
    BEQ  R8, R2, pss_idx_ldb
    LA   R1, s_ldw_r3_r2
    JMP  pss_idx_ld_done
pss_idx_ldb:
    LA   R1, s_ldbu_r3_r2
pss_idx_ld_done:
    CALL emit_str
    LI   R2, TK_PLUSEQ
    BEQ  R6, R2, pss_idx_add
    LA   R1, s_sub_r1_r3_r1
    JMP  pss_idx_op_done
pss_idx_add:
    LA   R1, s_add_r1_r3_r1
pss_idx_op_done:
    CALL emit_str
pss_idx_st:
    LI   R2, 1
    BEQ  R8, R2, pss_idx_stb
    LA   R1, s_stw_r1_r2
    CALL emit_str
    JMP  pss_done
pss_idx_stb:
    LA   R1, s_stb_r1_r2
    CALL emit_str

pss_done:
    ADDI SP, SP, 40
    POP  R8
    POP  R7
    POP  R6
    POP  LR
    RET

; =============================================================================
; Expression Parser (Recursive Descent -> result always in R1)
; Precedence (lowest to highest):
;   or_expr (||) -> and_expr (&&) -> bor (|) -> bxor (^) -> band (&)
;   -> eq (== !=) -> rel (< <= > >=) -> shift (<< >> >>>)
;   -> add (+ -) -> mul (* / %) -> unary (- ! ~ * &) -> postfix (a[i]) -> primary
; =============================================================================
parse_expr:
    JMP  parse_or

; Logical OR: || (short-circuit)
parse_or:
    PUSH LR
    PUSH R6
    CALL parse_and
por_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, TK_OROR
    BNE  R1, R2, por_done
    CALL next_tok
    CALL new_lbl
    MOV  R6, R1
    LA   R1, s_bne_r1_r0
    CALL emit_str
    MOV  R1, R6
    CALL emit_lbl_name
    CALL emit_nl
    CALL parse_and
    MOV  R1, R6
    CALL emit_lbl_def
    LA   R1, s_sne_r1_r0
    CALL emit_str
    JMP  por_loop
por_done:
    POP  R6
    POP  LR
    RET

; Logical AND: && (short-circuit)
parse_and:
    PUSH LR
    PUSH R6
    CALL parse_bor
pand_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, TK_ANDAND
    BNE  R1, R2, pand_done
    CALL next_tok
    CALL new_lbl
    MOV  R6, R1
    LA   R1, s_beq_r1_r0
    CALL emit_str
    MOV  R1, R6
    CALL emit_lbl_name
    CALL emit_nl
    CALL parse_bor
    MOV  R1, R6
    CALL emit_lbl_def
    LA   R1, s_sne_r1_r0
    CALL emit_str
    JMP  pand_loop
pand_done:
    POP  R6
    POP  LR
    RET

; Bitwise OR: |
parse_bor:
    PUSH LR
    CALL parse_bxor
pbor_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, 124            ; '|'
    BNE  R1, R2, pbor_done
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_bxor
    LA   R1, s_pop_r2_or
    CALL emit_str
    JMP  pbor_loop
pbor_done:
    POP  LR
    RET

; Bitwise XOR: ^
parse_bxor:
    PUSH LR
    CALL parse_band
pbx_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, 94             ; '^'
    BNE  R1, R2, pbx_done
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_band
    LA   R1, s_pop_r2_xor
    CALL emit_str
    JMP  pbx_loop
pbx_done:
    POP  LR
    RET

; Bitwise AND: &
parse_band:
    PUSH LR
    CALL parse_eq
pba_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, 38             ; '&'
    BNE  R1, R2, pba_done
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_eq
    LA   R1, s_pop_r2_and
    CALL emit_str
    JMP  pba_loop
pba_done:
    POP  LR
    RET

; Equality: == !=
parse_eq:
    PUSH LR
    PUSH R6
    CALL parse_rel
peq_loop:
    LDW  R6, R11, ST_TOK
    LI   R2, TK_EQ
    BEQ  R6, R2, peq_do
    LI   R2, TK_NE
    BNE  R6, R2, peq_done
peq_do:
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_rel
    LI   R2, TK_EQ
    BEQ  R6, R2, peq_e
    LA   R1, s_pop_r2_sne
    JMP  peq_em
peq_e:
    LA   R1, s_pop_r2_seq
peq_em:
    CALL emit_str
    JMP  peq_loop
peq_done:
    POP  R6
    POP  LR
    RET

; Relational: < <= > >=
parse_rel:
    PUSH LR
    PUSH R6
    CALL parse_shift
prel_loop:
    LDW  R6, R11, ST_TOK
    LI   R2, 60             ; '<'
    BEQ  R6, R2, prel_do
    LI   R2, 62             ; '>'
    BEQ  R6, R2, prel_do
    LI   R2, TK_LE
    BEQ  R6, R2, prel_do
    LI   R2, TK_GE
    BNE  R6, R2, prel_done
prel_do:
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_shift
    LI   R2, 60
    BEQ  R6, R2, prel_lt
    LI   R2, 62
    BEQ  R6, R2, prel_gt
    LI   R2, TK_LE
    BEQ  R6, R2, prel_le
    LA   R1, s_pop_r2_ge
    JMP  prel_em
prel_lt:
    LA   R1, s_pop_r2_lt
    JMP  prel_em
prel_gt:
    LA   R1, s_pop_r2_gt
    JMP  prel_em
prel_le:
    LA   R1, s_pop_r2_le
prel_em:
    CALL emit_str
    JMP  prel_loop
prel_done:
    POP  R6
    POP  LR
    RET

; Shift: << >> >>>
parse_shift:
    PUSH LR
    PUSH R6
    CALL parse_add
psh_loop:
    LDW  R6, R11, ST_TOK
    LI   R2, TK_SHL
    BEQ  R6, R2, psh_do
    LI   R2, TK_SAR
    BEQ  R6, R2, psh_do
    LI   R2, TK_SHR
    BNE  R6, R2, psh_done
psh_do:
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_add
    LI   R2, TK_SHL
    BEQ  R6, R2, psh_l
    LI   R2, TK_SAR
    BEQ  R6, R2, psh_a
    LA   R1, s_pop_r2_shr
    JMP  psh_em
psh_l:
    LA   R1, s_pop_r2_shl
    JMP  psh_em
psh_a:
    LA   R1, s_pop_r2_sar
psh_em:
    CALL emit_str
    JMP  psh_loop
psh_done:
    POP  R6
    POP  LR
    RET

; Additive: + -
parse_add:
    PUSH LR
    PUSH R6
    CALL parse_mul
padd_loop:
    LDW  R6, R11, ST_TOK
    LI   R2, 43             ; '+'
    BEQ  R6, R2, padd_do
    LI   R2, 45             ; '-'
    BNE  R6, R2, padd_done
padd_do:
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_mul
    LI   R2, 43
    BEQ  R6, R2, padd_p
    LA   R1, s_pop_r2_sub
    JMP  padd_em
padd_p:
    LA   R1, s_pop_r2_add
padd_em:
    CALL emit_str
    JMP  padd_loop
padd_done:
    POP  R6
    POP  LR
    RET

; Multiplicative: * / %
parse_mul:
    PUSH LR
    PUSH R6
    CALL parse_unary
pmul_loop:
    LDW  R6, R11, ST_TOK
    LI   R2, 42             ; '*'
    BEQ  R6, R2, pmul_do
    LI   R2, 47             ; '/'
    BEQ  R6, R2, pmul_do
    LI   R2, 37             ; '%'
    BNE  R6, R2, pmul_done
pmul_do:
    CALL next_tok
    LA   R1, s_push_r1
    CALL emit_str
    CALL parse_unary
    LI   R2, 42
    BEQ  R6, R2, pmul_m
    LI   R2, 47
    BEQ  R6, R2, pmul_d
    LA   R1, s_pop_r2_mod
    JMP  pmul_em
pmul_m:
    LA   R1, s_pop_r2_mul
    JMP  pmul_em
pmul_d:
    LA   R1, s_pop_r2_div
pmul_em:
    CALL emit_str
    JMP  pmul_loop
pmul_done:
    POP  R6
    POP  LR
    RET

; Unary: - ! ~ * &
parse_unary:
    PUSH LR
    LDW  R1, R11, ST_TOK
    LI   R2, 45             ; '-'
    BEQ  R1, R2, pu_neg
    LI   R2, 33             ; '!'
    BEQ  R1, R2, pu_not
    LI   R2, 126            ; '~'
    BEQ  R1, R2, pu_bnot
    LI   R2, 42             ; '*' deref
    BEQ  R1, R2, pu_deref
    LI   R2, 38             ; '&' addr-of
    BEQ  R1, R2, pu_addr
    CALL parse_primary
    POP  LR
    RET

pu_neg:
    CALL next_tok
    CALL parse_unary
    LA   R1, s_neg_r1
    CALL emit_str
    POP  LR
    RET
pu_not:
    CALL next_tok
    CALL parse_unary
    LA   R1, s_seq_r1_r0
    CALL emit_str
    POP  LR
    RET
pu_bnot:
    CALL next_tok
    CALL parse_unary
    LA   R1, s_bnot_r1
    CALL emit_str
    POP  LR
    RET
pu_deref:
    CALL next_tok
    CALL parse_unary
    LA   R1, s_ldw_r1_r1
    CALL emit_str
    POP  LR
    RET
pu_addr:
    CALL next_tok
    LDW  R1, R11, ST_TOK
    LI   R2, TK_IDENT
    BEQ  R1, R2, pua_ok
    LA   R1, s_err_id
    JMP  fatal
pua_ok:
    MOV  R1, R12
    CALL lsym_find
    BEQ  R1, R0, pua_glob
    LDW  R2, R1, 36
    PUSH R2
    LA   R1, s_addi_r1_fp
    CALL emit_str
    POP  R1
    CALL emit_num
    CALL emit_nl
    CALL next_tok
    POP  LR
    RET
pua_glob:
    LA   R1, s_la_r1_g
    CALL emit_str
    MOV  R1, R12
    CALL emit_str
    CALL emit_nl
    CALL next_tok
    POP  LR
    RET

; =============================================================================
; Primary + Postfix Indexing (e[i]) + Function Calls
; =============================================================================
parse_primary:
    PUSH LR
    PUSH R6
    PUSH R7
    ADDI SP, SP, -40

    LDW  R1, R11, ST_TOK
    LI   R2, TK_NUM
    BEQ  R1, R2, ppr_num
    LI   R2, TK_STR
    BEQ  R1, R2, ppr_str
    LI   R2, 40             ; '('
    BEQ  R1, R2, ppr_paren
    LI   R2, TK_IDENT
    BEQ  R1, R2, ppr_id
    LA   R1, s_err_expr
    JMP  fatal

ppr_num:
    LDW  R6, R11, ST_TOK_VAL
    LA   R1, s_li_r1
    CALL emit_str
    MOV  R1, R6
    CALL emit_num
    CALL emit_nl
    CALL next_tok
    JMP  ppr_post4

ppr_str:
    ; Emit string into DATA_BUF as _S<id>: .strz "..."
    LDW  R6, R11, ST_STR_ID
    ADDI R2, R6, 1
    STW  R2, R11, ST_STR_ID
    LI   R1, 1
    STW  R1, R11, ST_OUT_MODE
    LA   R1, s_s_pre
    CALL emit_str
    MOV  R1, R6
    CALL emit_num
    LA   R1, s_strz_open
    CALL emit_str
    MOV  R1, R12
    CALL emit_str
    LA   R1, s_strz_close
    CALL emit_str
    STW  R0, R11, ST_OUT_MODE

    ; Load address of _S<id> into R1
    LA   R1, s_la_r1_s
    CALL emit_str
    MOV  R1, R6
    CALL emit_num
    CALL emit_nl
    CALL next_tok
    JMP  ppr_post1          ; string literal indexes by byte!

ppr_paren:
    CALL next_tok
    CALL parse_expr
    LI   R1, 41             ; ')'
    CALL expect
    JMP  ppr_post4

ppr_id:
    MOV  R1, SP
    MOV  R2, R12
    CALL str_cpy
    CALL next_tok

    ; Check '(' -> function call
    LDW  R1, R11, ST_TOK
    LI   R2, 40             ; '('
    BNE  R1, R2, ppr_var
    MOV  R1, SP
    CALL parse_call_after_id
    JMP  ppr_post4

ppr_var:
    ; Local variable?
    MOV  R1, SP
    CALL lsym_find
    BEQ  R1, R0, ppr_glob
    LDW  R6, R1, 36
    LA   R1, s_ldw_r1_fp
    CALL emit_str
    MOV  R1, R6
    CALL emit_num
    CALL emit_nl
    JMP  ppr_post4

ppr_glob:
    MOV  R1, SP
    CALL gsym_find
    BNE  R1, R0, ppr_gok
    LA   R1, s_err_undef
    JMP  fatal
ppr_gok:
    LDW  R6, R1, 32         ; kind
    LDW  R7, R1, 36         ; val (if const)
    LI   R2, GK_CONST
    BNE  R6, R2, ppr_gvar
    LA   R1, s_li_r1
    CALL emit_str
    MOV  R1, R7
    CALL emit_num
    CALL emit_nl
    JMP  ppr_post4
ppr_gvar:
    LI   R2, GK_VAR
    BNE  R6, R2, ppr_garr
    LA   R1, s_la_r1_g
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    CALL emit_nl
    LA   R1, s_ldw_r1_r1
    CALL emit_str
    JMP  ppr_post4
ppr_garr:
    LA   R1, s_la_r1_g
    CALL emit_str
    MOV  R1, SP
    CALL emit_str
    CALL emit_nl
    LI   R2, GK_BARR
    BEQ  R6, R2, ppr_post1

ppr_post4:
    LI   R6, 4              ; element size = 4 bytes
    JMP  ppr_post_loop
ppr_post1:
    LI   R6, 1              ; element size = 1 byte

ppr_post_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, 91             ; '['
    BNE  R1, R2, ppr_done
    LA   R1, s_push_r1
    CALL emit_str
    CALL next_tok
    CALL parse_expr
    LI   R1, 93             ; ']'
    CALL expect
    LI   R2, 1
    BEQ  R6, R2, ppr_idx_b
    LA   R1, s_idx_w
    CALL emit_str
    JMP  ppr_idx_next
ppr_idx_b:
    LA   R1, s_idx_b
    CALL emit_str
ppr_idx_next:
    LI   R6, 4
    JMP  ppr_post_loop

ppr_done:
    ADDI SP, SP, 40
    POP  R7
    POP  R6
    POP  LR
    RET

; =============================================================================
; Function Call (after IDENT has been consumed and copied to R1, current tok is '(')
; Handles intrinsics: r32(a), w32(a,v), r8(a), w8(a,v)
; =============================================================================
parse_call_after_id:
    PUSH LR
    PUSH R6
    PUSH R7
    MOV  R6, R1             ; name ptr

    ; Check intrinsics r32, w32, r8, w8
    LA   R2, s_intr_r32
    CALL str_eq
    BNE  R1, R0, pc_r32
    MOV  R1, R6
    LA   R2, s_intr_w32
    CALL str_eq
    BNE  R1, R0, pc_w32
    MOV  R1, R6
    LA   R2, s_intr_r8
    CALL str_eq
    BNE  R1, R0, pc_r8
    MOV  R1, R6
    LA   R2, s_intr_w8
    CALL str_eq
    BNE  R1, R0, pc_w8

    ; Normal function call: push args left-to-right, CALL _F_<name>, adjust SP
    CALL next_tok           ; skip '('
    LI   R7, 0              ; argc = 0
pc_arg_loop:
    LDW  R1, R11, ST_TOK
    LI   R2, 41             ; ')'
    BEQ  R1, R2, pc_arg_done
    CALL parse_expr
    LA   R1, s_push_r1
    CALL emit_str
    ADDI R7, R7, 1
    LDW  R1, R11, ST_TOK
    LI   R2, 44             ; ','
    BNE  R1, R2, pc_arg_loop
    CALL next_tok
    JMP  pc_arg_loop

pc_arg_done:
    CALL next_tok           ; skip ')'
    LA   R1, s_call_f
    CALL emit_str
    MOV  R1, R6
    CALL emit_str
    CALL emit_nl
    BEQ  R7, R0, pc_ret
    LA   R1, s_addi_sp
    CALL emit_str
    SHLI R1, R7, 2          ; argc * 4
    CALL emit_num
    CALL emit_nl
    JMP  pc_ret

pc_r32:
    CALL next_tok           ; skip '('
    CALL parse_expr
    LI   R1, 41
    CALL expect
    LA   R1, s_ldw_r1_r1
    CALL emit_str
    JMP  pc_ret

pc_r8:
    CALL next_tok
    CALL parse_expr
    LI   R1, 41
    CALL expect
    LA   R1, s_ldbu_r1_r1
    CALL emit_str
    JMP  pc_ret

pc_w32:
    CALL next_tok
    CALL parse_expr
    LA   R1, s_push_r1
    CALL emit_str
    LI   R1, 44
    CALL expect
    CALL parse_expr
    LI   R1, 41
    CALL expect
    LA   R1, s_pop_r2_stw
    CALL emit_str
    JMP  pc_ret

pc_w8:
    CALL next_tok
    CALL parse_expr
    LA   R1, s_push_r1
    CALL emit_str
    LI   R1, 44
    CALL expect
    CALL parse_expr
    LI   R1, 41
    CALL expect
    LA   R1, s_pop_r2_stb
    CALL emit_str

pc_ret:
    POP  R7
    POP  R6
    POP  LR
    RET

; =============================================================================
; Keyword Table & String Constants
; =============================================================================
.algn
keyword_table:
    .word kw_func
    .word TK_FUNC
    .word kw_var
    .word TK_VAR
    .word kw_const
    .word TK_CONST
    .word kw_byte
    .word TK_BYTE
    .word kw_table
    .word TK_TABLE
    .word kw_bytes
    .word TK_BYTES
    .word kw_if
    .word TK_IF
    .word kw_else
    .word TK_ELSE
    .word kw_while
    .word TK_WHILE
    .word kw_for
    .word TK_FOR
    .word kw_return
    .word TK_RETURN
    .word kw_break
    .word TK_BREAK
    .word kw_continue
    .word TK_CONTINUE
    .word 0
    .word 0

kw_func:     .strz "func"
kw_var:      .strz "var"
kw_const:    .strz "const"
kw_byte:     .strz "byte"
kw_table:    .strz "table"
kw_bytes:    .strz "bytes"
kw_if:       .strz "if"
kw_else:     .strz "else"
kw_while:    .strz "while"
kw_for:      .strz "for"
kw_return:   .strz "return"
kw_break:    .strz "break"
kw_continue: .strz "continue"

s_intr_r32:  .strz "r32"
s_intr_w32:  .strz "w32"
s_intr_r8:   .strz "r8"
s_intr_w8:   .strz "w8"

s_hdr:       .strz "; Generated by ZeroStack ZLang Compiler (zsc)\n"
s_data_hdr:  .strz "\n; === Data Section ===\n.algn\n"
s_algn:      .strz ".algn\n"
s_lbl_pre:   .strz "_L"
s_f_pre:     .strz "\n_F_"
s_g_pre:     .strz "_G_"
s_s_pre:     .strz "_S"
s_colon_nl:  .strz ":\n"
s_word_0:    .strz "  .word 0\n"
s_word_sp:   .strz "  .word "
s_byte_sp:   .strz "  .byte "
s_zero_sp:   .strz "  .zero "
s_strz_open: .strz ": .strz \""
s_strz_close: .strz "\"\n"

s_prolog:    .strz "  PUSH LR\n  PUSH FP\n  MOV FP, SP\n"
s_epilog:    .strz "  MOV SP, FP\n  POP FP\n  POP LR\n  RET\n"
s_epilog0:   .strz "  LI R1, 0\n  MOV SP, FP\n  POP FP\n  POP LR\n  RET\n"

s_push_r1:   .strz "  PUSH R1\n"
s_push_r0:   .strz "  PUSH R0\n"
s_pop_r2:    .strz "  POP R2\n"
s_li_r1:     .strz "  LI R1, "
s_la_r1_g:   .strz "  LA R1, _G_"
s_la_r2_g:   .strz "  LA R2, _G_"
s_la_r1_s:   .strz "  LA R1, _S"
s_ldw_r1_fp: .strz "  LDW R1, FP, "
s_ldw_r2_fp: .strz "  LDW R2, FP, "
s_stw_r1_fp: .strz "  STW R1, FP, "
s_addi_r1_fp: .strz "  ADDI R1, FP, "
s_ldw_r1_r1:  .strz "  LDW R1, R1, 0\n"
s_ldbu_r1_r1: .strz "  LDBU R1, R1, 0\n"
s_ldw_r3_r2:  .strz "  LDW R3, R2, 0\n"
s_ldbu_r3_r2: .strz "  LDBU R3, R2, 0\n"
s_stw_r1_r2: .strz "  STW R1, R2, 0\n"
s_stb_r1_r2: .strz "  STB R1, R2, 0\n"
s_add_r1_r2_r1: .strz "  ADD R1, R2, R1\n"
s_sub_r1_r2_r1: .strz "  SUB R1, R2, R1\n"
s_add_r1_r3_r1: .strz "  ADD R1, R3, R1\n"
s_sub_r1_r3_r1: .strz "  SUB R1, R3, R1\n"
s_shli_r1_2: .strz "  SHLI R1, R1, 2\n"
s_pop_r2_add_push: .strz "  POP R2\n  ADD R1, R2, R1\n  PUSH R1\n"
s_jmp_sp:    .strz "  JMP "
s_beq_r1_r0: .strz "  BEQ R1, R0, "
s_bne_r1_r0: .strz "  BNE R1, R0, "
s_sne_r1_r0: .strz "  SNE R1, R1, R0\n"
s_seq_r1_r0: .strz "  SEQ R1, R1, R0\n"
s_neg_r1:    .strz "  SUB R1, R0, R1\n"
s_bnot_r1:   .strz "  LI R2, -1\n  XOR R1, R1, R2\n"
s_call_f:    .strz "  CALL _F_"
s_addi_sp:   .strz "  ADDI SP, SP, "

s_pop_r2_or:  .strz "  POP R2\n  OR R1, R2, R1\n"
s_pop_r2_xor: .strz "  POP R2\n  XOR R1, R2, R1\n"
s_pop_r2_and: .strz "  POP R2\n  AND R1, R2, R1\n"
s_pop_r2_seq: .strz "  POP R2\n  SEQ R1, R2, R1\n"
s_pop_r2_sne: .strz "  POP R2\n  SNE R1, R2, R1\n"
s_pop_r2_lt:  .strz "  POP R2\n  SLT R1, R2, R1\n"
s_pop_r2_gt:  .strz "  POP R2\n  SLT R1, R1, R2\n"
s_pop_r2_le:  .strz "  POP R2\n  SLT R1, R1, R2\n  XORI R1, R1, 1\n"
s_pop_r2_ge:  .strz "  POP R2\n  SLT R1, R2, R1\n  XORI R1, R1, 1\n"
s_pop_r2_shl: .strz "  POP R2\n  SHL R1, R2, R1\n"
s_pop_r2_sar: .strz "  POP R2\n  SAR R1, R2, R1\n"
s_pop_r2_shr: .strz "  POP R2\n  SHR R1, R2, R1\n"
s_pop_r2_add: .strz "  POP R2\n  ADD R1, R2, R1\n"
s_pop_r2_sub: .strz "  POP R2\n  SUB R1, R2, R1\n"
s_pop_r2_mul: .strz "  POP R2\n  MUL R1, R2, R1\n"
s_pop_r2_div: .strz "  POP R2\n  DIV R1, R2, R1\n"
s_pop_r2_mod: .strz "  POP R2\n  MOD R1, R2, R1\n"
s_idx_w:      .strz "  SHLI R1, R1, 2\n  POP R2\n  ADD R1, R2, R1\n  LDW R1, R1, 0\n"
s_idx_b:      .strz "  POP R2\n  ADD R1, R2, R1\n  LDBU R1, R1, 0\n"
s_pop_r2_stw: .strz "  POP R2\n  STW R1, R2, 0\n"
s_pop_r2_stb: .strz "  POP R2\n  STB R1, R2, 0\n"

s_err_pre:   .strz "[zsc] Syntax error on line "
s_err_mid:   .strz ": "
s_err_tok:   .strz " near '"
s_err_exp:   .strz "unexpected token"
s_err_const: .strz "expected constant integer"
s_err_top:   .strz "expected top-level decl"
s_err_id:    .strz "expected identifier"
s_err_eof:   .strz "unexpected EOF"
s_err_loop:  .strz "break/continue outside loop"
s_err_stmt:  .strz "invalid statement"
s_err_undef: .strz "undefined variable"
s_err_expr:  .strz "expected expression"
.algn
