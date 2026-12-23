# Segments, and a handler for each of the processor's 32 faults. Each saves the
# registers and calls machine_fault(saved) in faults.ghul, on a stack kept for it, so
# a fault caused by a full stack can be reported.

.set CODE, 8
.set TASK, 24

.section .text

# faults_on(): replaces the firmware's segments and handlers.
.globl faults_on
faults_on:
    lea     task(%rip), %rax
    lea     fault_stack_top(%rip), %rcx
    mov     %rcx, 36(%rax)                  # the first interrupt stack

    # The task segment's address is scattered over its descriptor.
    lea     segments + TASK(%rip), %rdx
    mov     %ax, 2(%rdx)
    shr     $16, %rax
    mov     %al, 4(%rdx)
    mov     %ah, 7(%rdx)
    shr     $16, %rax
    mov     %eax, 8(%rdx)

    # So is a handler's. Each stub below takes 16 bytes.
    lea     handlers(%rip), %rdi
    lea     stubs(%rip), %rsi
    mov     $32, %ecx
1:  mov     %rsi, %rax
    mov     %ax, (%rdi)
    movw    $CODE, 2(%rdi)
    movw    $0x8E01, 4(%rdi)                # present, interrupts off, first interrupt stack
    shr     $16, %rax
    mov     %ax, 6(%rdi)
    shr     $16, %rax
    mov     %eax, 8(%rdi)
    add     $16, %rdi
    add     $16, %rsi
    dec     %ecx
    jnz     1b

    sub     $24, %rsp
    movw    $segments_end - segments - 1, (%rsp)
    lea     segments(%rip), %rax
    mov     %rax, 2(%rsp)
    lgdt    (%rsp)
    movw    $32 * 16 - 1, (%rsp)
    lea     handlers(%rip), %rax
    mov     %rax, 2(%rsp)
    lidt    (%rsp)
    add     $24, %rsp

    lea     2f(%rip), %rax
    push    $CODE
    push    %rax
    lretq
2:  mov     $16, %eax
    mov     %eax, %ds
    mov     %eax, %es
    mov     %eax, %ss
    xor     %eax, %eax
    mov     %eax, %fs
    mov     %eax, %gs
    mov     $TASK, %eax
    ltr     %ax
    ret

# The processor pushes an error code for some faults. The stubs push 0 for the rest.
.balign 16
stubs:
.set vector, 0
.rept 32
    .balign 16
    .if vector != 8 && vector != 10 && vector != 11 && vector != 12 && vector != 13 && vector != 14 && vector != 17 && vector != 21 && vector != 29 && vector != 30
    push    $0
    .endif
    push    $vector
    jmp     save
    .set vector, vector + 1
.endr
.balign 16

save:
    push    %rax
    push    %rcx
    push    %rdx
    push    %rbx
    push    %rbp
    push    %rsi
    push    %rdi
    push    %r8
    push    %r9
    push    %r10
    push    %r11
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rdi
    and     $-16, %rsp
    cld
    call    machine_fault
    ud2

.globl machine_fault_address
machine_fault_address:
    mov     %cr2, %rax
    ret

.section .data
.balign 16
segments:
    .quad   0
    .quad   0x00AF9A000000FFFF              # code
    .quad   0x00CF92000000FFFF              # data
    .quad   0x0000890000000067              # the task segment, 104 bytes long
    .quad   0
segments_end:

.balign 16
task:
    .skip   102
    .word   104                             # no table of ports

.section .bss
.balign 16
handlers:
    .skip   32 * 16
    .skip   16384
.balign 16
fault_stack_top:
