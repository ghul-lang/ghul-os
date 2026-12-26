# Random numbers from the processor.
.section .rodata
no_random:
    .asciz  "the processor can't make random numbers"

.section .text

# $ghul_host_random_u32(): returns 32 random bits, which nobody can predict. The instruction can fail if the processor
# has run out of them for a moment.
.globl "$ghul_host_random_u32"
"$ghul_host_random_u32":
    push    %rbx
    mov     $1, %eax
    xor     %ecx, %ecx
    cpuid
    pop     %rbx
    bt      $30, %ecx
    jnc     2f
1:  rdrand  %eax
    jc      3f
    pause
    jmp     1b
2:  lea     no_random(%rip), %rdi
    jmp     "$ghul_stop"
3:  ret
