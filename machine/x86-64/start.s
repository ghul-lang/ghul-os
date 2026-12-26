# Where the kernel starts. The firmware loads the image at any address, and calls start in 64-bit mode, with the
# image's handle in rcx and the address of the system table in rdx. This adjusts the addresses in the image for where
# it was loaded (its relocations), changes to the kernel's own stack, and calls kernel_main(image, system_table),
# which is `Kernel.main`.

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

# word firmware_call(function, a, b, c, d, e): calls a function of the firmware, which takes its arguments as
# functions on Windows do. The registers that the kernel's code expects a call to keep are kept.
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

# word machine_workspace(): returns the address of 16 KB of zeroed memory, aligned to 16 bytes.
.globl machine_workspace
machine_workspace:
    lea     workspace(%rip), %rax
    ret

# Functions that return addresses, which are declared in the two files called machine.ghul.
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

# The collector looks for references in the stack, up to this address.
address "$libghul_stack_high", stack_top

address machine_call_table, call_table
address machine_throw_null_reference, null_reference_used

# machine_clear(address, length): sets memory to zero.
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

# machine_stop(status): stops the machine. If QEMU has the isa-debug-exit device, it ends with the exit status 2 *
# status + 1. Otherwise the processor stops for good. On a real PC, another device could be at that device's port, so
# this only uses it if the processor says that it is virtual.
.globl machine_stop
machine_stop:
    mov     $1, %eax
    xor     %ecx, %ecx
    cpuid                                   # this changes rbx, but machine_stop doesn't return
    bt      $31, %ecx
    jnc     1f
    mov     $0x501, %edx
    mov     %edi, %eax
    outl    %eax, %dx
1:  cli
    hlt
    jmp     1b

# machine_panic(text): writes text that ends with a zero byte to the first serial port, and stops the machine. It
# doesn't use the stack or any ghūl code.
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
    .asciz  "\r\nkernel panic: unexpected relocation type\r\n"

.section .bss
.balign 16
workspace:
    .skip   16384
.balign 4096
stack_guard:
    .skip   4096
    .skip   262144
stack_top:

# The firmware doesn't load an image unless it has a list of base relocations or is marked as one that can't move. So
# this is a list with one empty block. start applies the real relocations.
.section .reloc, "a"
    .long   0
    .long   10
    .word   0
