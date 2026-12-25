.macro each action
    .set i, 1
    .irp r, rdx, rbx, rsi, r8, r9, r10, r11, r12, r13, r14, r15, rbp
    \action \r
    .set i, i + 1
    .endr
.endm

.macro set_one r
    lea     i(%rdi), %\r
.endm

.macro check_one r
    lea     i(%rdi), %rcx
    cmp     %rcx, %\r
    je      1f
    inc     %eax
1:
.endm

# int check_all_registers(seed, count): sets every register to a value that depends on seed, and counts down from count.
# Returns how many registers then had a different value. A variable that belongs to the program's thread is checked too.
# rdi keeps the seed, and rcx the count.
.globl check_all_registers
check_all_registers:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp
    mov     %esi, %ecx
    imul    $1000003, %rdi, %rdi

    # Bits 13 and 14 of mxcsr select how to round. They come from the seed.
    mov     %edi, %eax
    and     $3, %eax
    shl     $13, %eax
    or      $0x1F80, %eax
    mov     %eax, 8(%rsp)
    ldmxcsr 8(%rsp)
    mov     %rdi, %fs:own@tpoff
    fldpi
    each    set_one
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    lea     100 + \n(%rdi), %rax
    movq    %rax, %xmm\n
    .endr

    cmp     %rcx, %rcx                      # nothing below but dec and jnz changes flags
2:  dec     %ecx
    jnz     2b

    xor     %eax, %eax
    each    check_one
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    lea     100 + \n(%rdi), %rcx
    movq    %xmm\n, %rdx
    cmp     %rcx, %rdx
    je      1f
    inc     %eax
1:
    .endr
    cmp     %rdi, %fs:own@tpoff
    je      1f
    inc     %eax
1:  stmxcsr 12(%rsp)
    mov     8(%rsp), %ecx
    cmp     12(%rsp), %ecx
    je      1f
    inc     %eax
1:  fldpi
    fucomip %st(1), %st
    fstp    %st
    je      1f
    inc     %eax
1:  movl    $0x1F80, 8(%rsp)
    ldmxcsr 8(%rsp)
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .tbss, "awT", @nobits
.balign 8
own:
    .skip   8
