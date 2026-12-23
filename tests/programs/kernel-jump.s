.globl jump_to_kernel
jump_to_kernel:
    mov     $0x100000, %eax
    jmp     *%rax
