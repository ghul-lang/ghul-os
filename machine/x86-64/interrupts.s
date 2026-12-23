# Segments, and the handlers for faults and interrupts.
#
# - 0 to 31, the processor's faults: machine_fault(saved) in faults.ghul, on a stack
#   kept for it, so that a fault caused by a full stack can be reported.
# - 32 to 47, the old interrupt controllers, and 48, the timer: machine_interrupt(vector)
#   in timer.ghul, on the stack of whatever was interrupted, which then carries on.
# - 255, which the interrupt controller raises when an interrupt went away: nothing.

.set CODE, 8
.set TASK, 24
.set FAULTS, 32
.set HANDLERS, 49
.set SPURIOUS, 255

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
    mov     $0x8E01, %edx                   # present, interrupts off, first interrupt stack
    xor     %ecx, %ecx
1:  cmp     $FAULTS, %ecx
    jne     3f
    mov     $0x8E00, %edx                   # the same, on the stack in use
3:  mov     %rsi, %rax
    call    set_handler
    add     $16, %rdi
    add     $16, %rsi
    inc     %ecx
    cmp     $HANDLERS, %ecx
    jne     1b

    lea     handlers + SPURIOUS * 16(%rip), %rdi
    lea     ignore(%rip), %rax
    call    set_handler

    sub     $24, %rsp
    movw    $segments_end - segments - 1, (%rsp)
    lea     segments(%rip), %rax
    mov     %rax, 2(%rsp)
    lgdt    (%rsp)
    movw    $256 * 16 - 1, (%rsp)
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

# Has the entry at rdi run the code at rax, with the flags in dx.
set_handler:
    mov     %ax, (%rdi)
    movw    $CODE, 2(%rdi)
    mov     %dx, 4(%rdi)
    shr     $16, %rax
    mov     %ax, 6(%rdi)
    shr     $16, %rax
    mov     %eax, 8(%rdi)
    ret

# The processor pushes an error code for some faults. The stubs push 0 for the rest.
.balign 16
stubs:
.set vector, 0
.rept HANDLERS
    .balign 16
    .if vector != 8 && vector != 10 && vector != 11 && vector != 12 && vector != 13 && vector != 14 && vector != 17 && vector != 21 && vector != 29 && vector != 30
    push    $0
    .endif
    push    $vector
    .if vector < FAULTS
    jmp     save
    .else
    jmp     interrupt
    .endif
    .set vector, vector + 1
.endr
.balign 16

# In the order the unwinder has them, with room for the stack pointer and the place.
save:
    sub     $136, %rsp
    mov     %rax, (%rsp)
    mov     %rdx, 8(%rsp)
    mov     %rcx, 16(%rsp)
    mov     %rbx, 24(%rsp)
    mov     %rsi, 32(%rsp)
    mov     %rdi, 40(%rsp)
    mov     %rbp, 48(%rsp)
    mov     %r8, 64(%rsp)
    mov     %r9, 72(%rsp)
    mov     %r10, 80(%rsp)
    mov     %r11, 88(%rsp)
    mov     %r12, 96(%rsp)
    mov     %r13, 104(%rsp)
    mov     %r14, 112(%rsp)
    mov     %r15, 120(%rsp)
    mov     %rsp, %rdi
    mov     %rsp, %rbx
    and     $-16, %rsp
    cld
    call    machine_fault
    mov     %rbx, %rsp
    mov     (%rsp), %rax
    mov     8(%rsp), %rdx
    mov     16(%rsp), %rcx
    mov     24(%rsp), %rbx
    mov     32(%rsp), %rsi
    mov     40(%rsp), %rdi
    mov     64(%rsp), %r8
    mov     72(%rsp), %r9
    mov     80(%rsp), %r10
    mov     88(%rsp), %r11
    add     $152, %rsp
    iretq

# The interrupted code expects every register back. rbx keeps the stack pointer,
# because the floating point registers are saved at a multiple of 16.
interrupt:
    push    %rax
    push    %rcx
    push    %rdx
    push    %rbx
    push    %rsi
    push    %rdi
    push    %r8
    push    %r9
    push    %r10
    push    %r11
    mov     80(%rsp), %rdi
    mov     %rsp, %rbx
    sub     $512, %rsp
    and     $-16, %rsp
    fxsave64 (%rsp)
    cld
    call    machine_interrupt
    fxrstor64 (%rsp)
    mov     %rbx, %rsp
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %rdi
    pop     %rsi
    pop     %rbx
    pop     %rdx
    pop     %rcx
    pop     %rax
    add     $16, %rsp
ignore:
    iretq

.globl interrupts_off
interrupts_off:
    cli
    ret

.globl interrupts_on
interrupts_on:
    sti
    ret

# The processor takes no interrupt between sti and hlt.
.globl interrupts_wait
interrupts_wait:
    sti
    hlt
    ret

# word timestamp()
.globl timestamp
timestamp:
    rdtsc
    shl     $32, %rdx
    or      %rdx, %rax
    ret

# word model_register(number), and model_register_set(number, value)
.globl model_register
model_register:
    mov     %edi, %ecx
    rdmsr
    shl     $32, %rdx
    or      %rdx, %rax
    ret

.globl model_register_set
model_register_set:
    mov     %edi, %ecx
    mov     %esi, %eax
    mov     %rsi, %rdx
    shr     $32, %rdx
    wrmsr
    ret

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
    .skip   256 * 16
    .skip   16384
.balign 16
fault_stack_top:
