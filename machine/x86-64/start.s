# UEFI entry for x86-64. The firmware calls start in 64-bit mode, with the image
# handle in rcx and the system table in rdx, at whatever address it loaded the
# image. This applies the image's relocations, moves to the kernel's own stack and
# calls the ghūl function kernel_main(image, system_table).

.section .text
.globl start
start:
    mov     %rcx, %r12
    mov     %rdx, %r13

    lea     image_base(%rip), %rbx
    lea     relocations(%rip), %rsi
    lea     relocations_end(%rip), %rdi
1:  cmp     %rdi, %rsi
    jae     2f
    cmpl    $8, 8(%rsi)                 # R_X86_64_RELATIVE is the only kind the link leaves
    jne     3f
    mov     (%rsi), %rax
    mov     16(%rsi), %rcx
    add     %rbx, %rcx
    mov     %rcx, (%rbx, %rax)
    add     $24, %rsi
    jmp     1b

2:  lea     stack_top(%rip), %rsp
    xor     %ebp, %ebp
    mov     %r12, %rdi
    mov     %r13, %rsi
    call    kernel_main
    mov     $1, %edi
    jmp     machine_stop

3:  lea     bad_relocation(%rip), %rdi
    jmp     machine_panic

# word firmware_call(function, a, b, c, d, e): calls a UEFI function, which takes its
# arguments as Windows does. It preserves every register System V code expects kept.
.globl firmware_call
firmware_call:
    .cfi_startproc
    push    %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    mov     %rsp, %rbp
    .cfi_def_cfa_register %rbp
    sub     $48, %rsp
    mov     %rdi, %rax
    mov     %r9, 32(%rsp)
    mov     %r8, %r9
    mov     %rcx, %r8
    mov     %rsi, %rcx
    call    *%rax
    leave
    .cfi_def_cfa %rsp, 8
    ret
    .cfi_endproc

# word machine_workspace(): 16 KB of zeroed memory, aligned to 16 bytes.
.globl machine_workspace
machine_workspace:
    lea     workspace(%rip), %rax
    ret

# The addresses machine.ghul asks for.
.macro address name, symbol
.globl \name
\name:
    lea     \symbol(%rip), %rax
    ret
.endm

address machine_image_start, image_base
address machine_code_start, code_start
address machine_code_end, code_end
address machine_stack_guard, stack_guard
address machine_stack_end, stack_top

# The collector reads the stack up to here.
address "$libghul_stack_high", stack_top

address machine_call_table, call_table
address machine_throw_null_reference, null_reference_used

# machine_clear(address, length)
.globl machine_clear
machine_clear:
    .cfi_startproc
    mov     %rsi, %rcx
    xor     %eax, %eax
    rep stosb
    ret
    .cfi_endproc

.globl port_out
port_out:
    mov     %edi, %edx
    mov     %esi, %eax
    outb    %al, %dx
    ret

.globl port_in
port_in:
    mov     %edi, %edx
    xor     %eax, %eax
    inb     %dx, %al
    ret

.globl port_out_long
port_out_long:
    mov     %edi, %edx
    mov     %esi, %eax
    outl    %eax, %dx
    ret

.globl port_in_long
port_in_long:
    mov     %edi, %edx
    inl     %dx, %eax
    ret

# machine_stop(status): ends QEMU with exit status 2 * status + 1 if it has the
# isa-debug-exit device. Otherwise the processor halts for good.
.globl machine_stop
machine_stop:
    mov     $0x501, %edx
    mov     %edi, %eax
    outl    %eax, %dx
1:  cli
    hlt
    jmp     1b

# machine_panic(text): writes a NUL-terminated message to the first serial port, and
# stops. It uses no stack and no ghūl code.
.globl machine_panic
machine_panic:
    mov     %rdi, %rsi
1:  lodsb
    test    %al, %al
    jz      3f
    mov     %al, %cl
    mov     $0x3FD, %edx
2:  inb     %dx, %al
    test    $0x20, %al
    jz      2b
    mov     %cl, %al
    mov     $0x3F8, %edx
    outb    %al, %dx
    jmp     1b
3:  mov     $2, %edi
    jmp     machine_stop

.section .rodata
bad_relocation:
    .asciz  "\r\nkernel stopped: unexpected relocation type\r\n"

.section .bss
.balign 16
workspace:
    .skip   16384
.balign 4096
stack_guard:
    .skip   4096
    .skip   262144
stack_top:

# The firmware refuses an image that has no base relocations and isn't marked as
# fixed, so this is one empty block. start applies the real ones.
.section .reloc, "a"
    .long   0
    .long   10
    .word   0
