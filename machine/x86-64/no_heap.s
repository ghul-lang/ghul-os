# Lets a kernel link that has allocating code in it, and stops when that code runs.
# Without this file, reaching for the heap is an error when the kernel is built.

.macro refuse name, text
.section .rodata
9:  .asciz  "\r\nkernel stopped: \text\r\n"
.section .text
.globl "\name"
"\name":
    lea     9b(%rip), %rdi
    jmp     machine_panic
.endm

refuse $ghul_alloc, "memory was allocated"
refuse $ghul_alloc_atomic, "memory was allocated"
refuse $ghul_static_init, "a static field was initialized"
