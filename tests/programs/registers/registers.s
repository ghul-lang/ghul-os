# Functions that set every register, do something, and return how many registers didn't keep their value.
.macro keep
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
.endm

.macro set
    .set i, 1
    .irp r, rdx, rbx, rsi, rdi, rbp, r8, r9, r10, r12, r13, r14, r15
    movabs  $0x1234567800000000 + i, %\r
    .set i, i + 1
    .endr
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    movq    %rbx, %xmm\n
    .endr
.endm

# Leaves in eax how many registers don't have the value that `set` gave them. This changes rcx.
.macro count
    xor     %eax, %eax
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    movq    %xmm\n, %rcx
    cmp     %rbx, %rcx
    je      1f
    inc     %eax
1:
    .endr
    .set i, 1
    .irp r, rdx, rbx, rsi, rdi, rbp, r8, r9, r10, r12, r13, r14, r15
    movabs  $0x1234567800000000 + i, %rcx
    cmp     %rcx, %\r
    je      1f
    inc     %eax
1:
    .set i, i + 1
    .endr
.endm

.macro finish
    pop     %rdi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.endm

.globl check_calls
check_calls:
    keep
2:  set
    mov     $0x204, %eax                    # to give back memory it doesn't have
    syscall
    count
    test    %eax, %eax
    jnz     3f
    decl    (%rsp)
    jnz     2b
3:  finish

.globl check_interrupts
check_interrupts:
    keep
    set
    mov     (%rsp), %ecx
2:  dec     %ecx
    jnz     2b
    count
    finish
