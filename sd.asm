; Minimal x86-64 disassembler (NASM syntax, Linux)
; ------------------------------------------------------------
; Build:
;   nasm -felf64 sd.asm -o sd.o
;   ld -o sd sd.o
;
; Usage:
;   ./sd <raw_file>
;
; Example:
;   printf '\x90' > test.bin
;   ./sd test.bin
;
;
; Supported:
;   0x90        nop
;   0xC3        ret
;   0xCC        int3
;   0x50–57     push r64
;   0x58–5F     pop r64
;   0xB8–BF     mov r64, imm32
;   0x89 /r     mov r/m64, r64 (reg–reg only)
;   0x8B /r     mov r64, r/m64 (reg–reg only)
; ------------------------------------------------------------

%define SYS_read    0
%define SYS_write   1
%define SYS_open    2
%define SYS_close   3
%define SYS_exit    60
%define O_RDONLY    0

BITS 64
DEFAULT REL

SECTION .data
reg_names: dq reg_rax, reg_rcx, reg_rdx, reg_rbx
           dq reg_rsp, reg_rbp, reg_rsi, reg_rdi
           dq reg_r8, reg_r9, reg_r10, reg_r11
           dq reg_r12, reg_r13, reg_r14, reg_r15

reg_rax: db "rax",0
reg_rcx: db "rcx",0
reg_rdx: db "rdx",0
reg_rbx: db "rbx",0
reg_rsp: db "rsp",0
reg_rbp: db "rbp",0
reg_rsi: db "rsi",0
reg_rdi: db "rdi",0
reg_r8:  db "r8",0
reg_r9:  db "r9",0
reg_r10: db "r10",0
reg_r11: db "r11",0
reg_r12: db "r12",0
reg_r13: db "r13",0
reg_r14: db "r14",0
reg_r15: db "r15",0

prefix_nop: db "nop",0
prefix_ret: db "ret",0
prefix_int3: db "int3",0
prefix_push: db "push ",0
prefix_pop:  db "pop ",0
prefix_mov:  db "mov ",0
comma_sp:    db ", ",0
hex_prefix:  db "0x",0
nl:          db 10,0

SECTION .bss
inbuf: resb 65536

SECTION .text
GLOBAL _start

; ------------------------------------------------------------
; Entry
; ------------------------------------------------------------
_start:
    ; argv[1]
    mov     rsi, [rsp+16]
    xor     eax, eax
    mov     edi, SYS_open
    mov     rax, SYS_open
    mov     rdi, rsi
    mov     esi, O_RDONLY
    syscall
    cmp     eax, 0
    js      .exit

    mov     edi, eax        ; fd
    mov     eax, SYS_read
    mov     rsi, inbuf
    mov     edx, 65536
    syscall
    cmp     eax, 0
    jle     .exit
    mov     r13, rax        ; size
    xor     r14, r14        ; offset

.disasm_loop:
    cmp     r14, r13
    jae     .exit

    movzx   eax, byte [inbuf + r14]
    inc     r14

    cmp     al, 0x90
    je      .emit_nop
    cmp     al, 0xC3
    je      .emit_ret
    cmp     al, 0xCC
    je      .emit_int3

    cmp     al, 0x50
    jb      .chk_pop
    cmp     al, 0x57
    jbe     .emit_push

.chk_pop:
    cmp     al, 0x58
    jb      .chk_movimm
    cmp     al, 0x5F
    jbe     .emit_pop

.chk_movimm:
    cmp     al, 0xB8
    jb      .chk_movrr
    cmp     al, 0xBF
    jbe     .emit_movimm

.chk_movrr:
    cmp     al, 0x89
    je      .emit_mov89
    cmp     al, 0x8B
    je      .emit_mov8B

    jmp     .disasm_loop

; ------------------------------------------------------------
; Emitters
; ------------------------------------------------------------
.emit_nop:
    lea rdi, [rel prefix_nop]
    call puts
    jmp .disasm_loop

.emit_ret:
    lea rdi, [rel prefix_ret]
    call puts
    jmp .disasm_loop

.emit_int3:
    lea rdi, [rel prefix_int3]
    call puts
    jmp .disasm_loop

.emit_push:
    mov bl, al
    sub bl, 0x50
    movzx ebx, bl
    lea rdi, [rel prefix_push]
    call puts_no_nl
    mov rdi, [reg_names + rbx*8]
    call puts
    jmp .disasm_loop

.emit_pop:
    mov bl, al
    sub bl, 0x58
    movzx ebx, bl
    lea rdi, [rel prefix_pop]
    call puts_no_nl
    mov rdi, [reg_names + rbx*8]
    call puts
    jmp .disasm_loop

.emit_movimm:
    mov bl, al
    sub bl, 0xB8
    movzx ebx, bl
    mov edx, dword [inbuf + r14]
    add r14, 4
    lea rdi, [rel prefix_mov]
    call puts_no_nl
    mov rdi, [reg_names + rbx*8]
    call puts_no_nl
    lea rdi, [rel comma_sp]
    call puts_no_nl
    lea rdi, [rel hex_prefix]
    call puts_no_nl
    mov edi, edx
    call print_hex32
    call put_nl
    jmp .disasm_loop

.emit_mov89:
    movzx ebx, byte [inbuf + r14]
    inc r14
    mov edx, ebx
    shr edx, 3
    and edx, 7
    and ebx, 7
    lea rdi, [rel prefix_mov]
    call puts_no_nl
    mov rdi, [reg_names + rbx*8]
    call puts_no_nl
    lea rdi, [rel comma_sp]
    call puts_no_nl
    mov rdi, [reg_names + rdx*8]
    call puts
    jmp .disasm_loop

.emit_mov8B:
    movzx ebx, byte [inbuf + r14]
    inc r14
    mov edx, ebx
    shr edx, 3
    and edx, 7
    and ebx, 7
    lea rdi, [rel prefix_mov]
    call puts_no_nl
    mov rdi, [reg_names + rdx*8]
    call puts_no_nl
    lea rdi, [rel comma_sp]
    call puts_no_nl
    mov rdi, [reg_names + rbx*8]
    call puts
    jmp .disasm_loop

.exit:
    mov eax, SYS_exit
    xor edi, edi
    syscall

; ------------------------------------------------------------
; Helpers
; ------------------------------------------------------------
puts:           ; rdi = string
    push rdi
    call strlen
    pop rdi
    mov rsi, rdi
    mov rdx, rax
    mov edi, 1
    mov eax, SYS_write
    syscall
    ret

puts_no_nl:     ; rdi = string
    push rdi
    call strlen
    pop rdi
    mov rsi, rdi
    mov rdx, rax
    mov edi, 1
    mov eax, SYS_write
    syscall
    ret

put_nl:
    lea rdi, [rel nl]
    call puts
    ret

strlen:         ; rdi = str, return rax = len
    xor eax, eax
.len_loop:
    cmp byte [rdi+rax], 0
    je .len_done
    inc rax
    jmp .len_loop
.len_done:
    ret

print_hex32:    ; edi = value
    mov ecx, 8
.hex_loop:
    mov eax, edi
    shr eax, 28
    and eax, 0xF
    cmp al, 9
    jbe .digit
    add al, 'A' - 10
    jmp .out
.digit:
    add al, '0'
.out:
    push rcx
    mov [rsp-1], al
    mov rsi, rsp-1
    mov rdx, 1
    mov edi, 1
    mov eax, SYS_write
    syscall
    pop rcx
    shl edi, 4
    loop .hex_loop
    ret
