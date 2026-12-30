# The processor's segments, and the handlers for faults, interrupts and system calls. The processor gives each fault
# and interrupt a number:
#
# - 0 to 31 are faults. The handler calls machine_fault(saved) in faults.ghul. It uses a separate stack, so that it
#   can report a fault that a full stack caused
# - 32 to 47 are from the old interrupt controllers, 48 is the first processor's timer, 49 to 63 are devices, 64 is
#   the timer of any other processor, and 65 is from another processor. The handler calls
#   machine_interrupt(vector) in timer.ghul. It uses the stack that was in use, or the kernel's if a process was
#   running. The code that was interrupted then continues, unless the process has to stop running. The handler doesn't
#   take the kernel lock, so it must only change this processor's own data and what is made for several processors
# - 255 is what the interrupt controller raises if an interrupt went away. The handler ignores it

.include "machine/x86-64/processor.inc"

.set CODE, 8
.set DATA, 16
.set USER_DATA, 24
.set USER_CODE, 32
.set TASK, 40
.set NMI, 2
.set FAULTS, 32
.set HANDLERS, 66
.set SPURIOUS, 255

# The address in gs, and the one that swapgs exchanges it with.
.set GS_BASE, 0xC0000101
.set OTHER_GS_BASE, 0xC0000102

# Sets the address that a thread's own storage ends at, from rax. This changes rax, rcx and rdx.
.set THREAD, 0xC0000100
.macro set_thread
    mov     %rax, %rdx
    shr     $32, %rdx
    mov     $THREAD, %ecx
    wrmsr
.endm

.macro set_kernel_thread
    mov     %gs:CPU_THREAD, %rax
    set_thread
.endm

.macro set_program_thread
    mov     %gs:CPU_PROCESS_STATE, %rax
    mov     STATE_THREAD(%rax), %rax
    set_thread
.endm

# Makes gs the kernel's, at the start of a handler, if a process was running. The code segment that was in use is at
# `at` on the stack.
.macro enter_kernel at
    testb   $3, \at(%rsp)
    jz      9f
    swapgs
9:
.endm

.section .text

# faults_on(): replaces the firmware's segments and handlers with the kernel's, and gives the first processor its data and
# the kernel lock.
.globl faults_on
faults_on:
    # The address of a handler is in three separate parts. Each stub below takes 16 bytes.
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

    lea     first_processor(%rip), %rdi
    lea     stack_guard(%rip), %rax
    mov     %rax, CPU_STACK_GUARD(%rdi)
    lea     stack_top(%rip), %rax
    mov     %rax, CPU_STACK_END(%rdi)
    movb    $1, CPU_HAS_LOCK(%rdi)
    movq    $1, CPU_STARTED_AT(%rdi)
    movl    $1, lock_next(%rip)
    lea     fault_stack_top(%rip), %rsi

# processor_on(data, fault_stack): makes this processor use its own data, segments and fault stack, and the kernel's
# handlers. The data already has the addresses of the processor's stack.
.globl processor_on
processor_on:
    movw    $104, CPU_TASK + 102(%rdi)      # no table of ports
    mov     %rsi, CPU_TASK + 36(%rdi)       # the first interrupt stack

    .irp at, 0, 8, 16, 24, 32, 40, 48
    mov     segments + \at(%rip), %rax
    mov     %rax, CPU_SEGMENTS + \at(%rdi)
    .endr

    # The address of the task segment is in four separate parts of its descriptor.
    lea     CPU_TASK(%rdi), %rax
    lea     CPU_SEGMENTS + TASK(%rdi), %rdx
    mov     %ax, 2(%rdx)
    shr     $16, %rax
    mov     %al, 4(%rdx)
    mov     %ah, 7(%rdx)
    shr     $16, %rax
    mov     %eax, 8(%rdx)

    sub     $24, %rsp
    movw    $segments_end - segments - 1, (%rsp)
    lea     CPU_SEGMENTS(%rdi), %rax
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
2:  mov     $DATA, %eax
    mov     %eax, %ds
    mov     %eax, %es
    mov     %eax, %ss
    xor     %eax, %eax
    mov     %eax, %fs
    mov     %eax, %gs

    # This comes after the segments, because loading fs and gs can change their addresses.
    mov     %rdi, %rax
    mov     %rdi, %rdx
    shr     $32, %rdx
    mov     $GS_BASE, %ecx
    wrmsr
    xor     %eax, %eax
    xor     %edx, %edx
    mov     $OTHER_GS_BASE, %ecx
    wrmsr
    lea     CPU_THREAD(%rdi), %rax
    mov     %rax, (%rax)
    set_thread
    mov     $TASK, %eax
    ltr     %ax
    ret

# Makes the entry at rdi run the code at rax, with the flags in dx.
set_handler:
    mov     %ax, (%rdi)
    movw    $CODE, 2(%rdi)
    mov     %dx, 4(%rdi)
    shr     $16, %rax
    mov     %ax, 6(%rdi)
    shr     $16, %rax
    mov     %eax, 8(%rdi)
    ret

# The processor pushes an error code for some faults. For the rest, these stubs push 0, so that the stack always has
# the same layout.
.balign 16
stubs:
.set vector, 0
.rept HANDLERS
    .balign 16
    .if vector != 8 && vector != 10 && vector != 11 && vector != 12 && vector != 13 && vector != 14 && vector != 17 && vector != 21 && vector != 29 && vector != 30
    push    $0
    .endif
    push    $vector
    .if vector == NMI
    jmp     nmi
    .elseif vector < FAULTS
    jmp     save
    .else
    jmp     interrupt
    .endif
    .set vector, vector + 1
.endr
.balign 16

# A processor that stops the kernel sends this interrupt to the others, because they can't turn it off. They never
# continue, so it doesn't matter what this one interrupted.
nmi:
    cmpq    $0, processor_that_stops(%rip)
    je      save
1:  cli
    hlt
    jmp     1b

# Saves the registers in the order that the unwinder uses, with room for the stack pointer and the address in the
# code.
save:
    enter_kernel 24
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
    testb   $3, 160(%rbx)                   # whether it was in a process
    jz      1f

    call    kernel_lock

    # If a process wrote to a page that it can only read, `Checkpoints` can have protected the page. checkpoints_allow
    # then lets the process write, and the process continues as if nothing had happened. That doesn't allocate, so it
    # can run with the process's thread storage.
    cmpl    $14, 136(%rbx)
    jne     2f
    mov     144(%rbx), %eax
    and     $3, %eax
    cmp     $3, %eax
    jne     2f
    sub     $512, %rsp
    fxsave64 (%rsp)
    ldmxcsr default_mode(%rip)
    mov     %cr2, %rdi
    call    checkpoints_allow
    fxrstor64 (%rsp)
    add     $512, %rsp
    test    %eax, %eax
    jnz     restore

    # Handle it on the stack that system calls use, because the collector looks for references there.
2:  mov     %gs:CPU_STACK, %rsp
    and     $-16, %rsp
    set_kernel_thread
    mov     %rbx, %rdi
1:  call    machine_fault
    testb   $3, 160(%rbx)
    jz      1f
    set_program_thread
restore:
1:  mov     %rbx, %rsp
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
    jmp     return

# The interrupted code needs every register to stay the same. rbx keeps the stack pointer, because the floating point
# registers have to be saved at a multiple of 16.
interrupt:
    enter_kernel 24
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
    ldmxcsr default_mode(%rip)
    cld

    # This doesn't allocate, so it can run with the process's thread storage.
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

# Returns to the code that a fault or an interrupt happened in, with its registers as they were. If that was a process
# that has to stop running, this goes to user_mode_left instead.
return:
    testb   $3, 8(%rsp)
    jz      ignore
    cmpb    $0, %gs:CPU_IS_TO_LEAVE
    jne     user_mode_left

    # A fault took the kernel lock, but an interrupt didn't.
    cmpb    $0, %gs:CPU_HAS_LOCK
    je      1f
    unlock_kernel
1:  swapgs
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

# Halts without the kernel lock. The registers go on the stack, because the collector looks for references there and
# another processor can run it meanwhile. The processor doesn't accept an interrupt between sti and hlt, so hlt can't
# miss one. If user_mode_leave has run since the last user_mode_stay, this doesn't halt.
.globl interrupts_wait
interrupts_wait:
    cli
    .irp name, rbx, rbp, r12, r13, r14, r15
    push    %\name
    .endr
    mov     %rsp, %gs:CPU_STACK
    unlock_kernel
    cmpb    $0, %gs:CPU_IS_TO_LEAVE
    jne     1f
    sti
    hlt
    cli
1:  movb    $0, %gs:CPU_IS_TO_LEAVE
    call    kernel_lock
    add     $48, %rsp
    sti
    ret

# interrupts_wait_to_leave(): does the same, but after an interrupt that doesn't run user_mode_leave, it halts again.
.globl interrupts_wait_to_leave
interrupts_wait_to_leave:
    cli
    .irp name, rbx, rbp, r12, r13, r14, r15
    push    %\name
    .endr
    mov     %rsp, %gs:CPU_STACK
    unlock_kernel
1:  cmpb    $0, %gs:CPU_IS_TO_LEAVE
    jne     2f
    sti
    hlt
    cli
    jmp     1b
2:  movb    $0, %gs:CPU_IS_TO_LEAVE
    call    kernel_lock
    add     $48, %rsp
    sti
    ret

# processor_delay(): waits for a random time of up to RACE_DELAY microseconds, at about 4 GHz. It is where another processor or
# an interrupt could come between two steps, so that tests find the mistakes there. RACE_DELAY is normally 0.
.globl processor_delay
processor_delay:
.if RACE_DELAY
    rdtsc
    mov     %eax, %r8d                      # when this started
    imul    $0x9E3779B1, %eax, %eax
    xor     %edx, %edx
    mov     $RACE_DELAY * 4000, %ecx
    div     %ecx
    mov     %edx, %ecx                      # how many cycles to wait for
1:  pause
    rdtsc
    sub     %r8d, %eax
    cmp     %ecx, %eax
    jb      1b
.endif
    ret

# processor_clear_unlocked(address, length): sets memory to zero without the kernel lock. It accepts interrupts meanwhile.
# During a system call, CPU_STACK is where the stack has to be when the process stops, so this restores it.
.globl processor_clear_unlocked
processor_clear_unlocked:
    cli
    .irp name, rbx, rbp, r12, r13, r14, r15
    push    %\name
    .endr
    push    %gs:CPU_STACK
    mov     %rsp, %gs:CPU_STACK
    unlock_kernel
    sti
    call    processor_delay
    mov     %rsi, %rcx
    xor     %eax, %eax
    rep stosb
    call    processor_delay
    cli
    call    kernel_lock
    pop     %gs:CPU_STACK
    add     $48, %rsp
    sti
    ret

# processor_copy_pages_unlocked(list, count, size): copies pages without the kernel lock, in the same way. Each entry in the list has
# the address to copy to and the address of the page, or 0 to leave it out. `size` is how many bytes there are from one entry to the next.
.globl processor_copy_pages_unlocked
processor_copy_pages_unlocked:
    cli
    .irp name, rbx, rbp, r12, r13, r14, r15
    push    %\name
    .endr
    push    %gs:CPU_STACK
    mov     %rsp, %gs:CPU_STACK
    unlock_kernel
    sti
    mov     %rdi, %rbx
    mov     %rsi, %rbp
    mov     %rdx, %r12
    call    processor_delay
    test    %rbp, %rbp
    jz      3f
1:  mov     8(%rbx), %rsi
    test    %rsi, %rsi
    jz      2f
    mov     (%rbx), %rdi
    mov     $512, %ecx
    rep movsq
2:  add     %r12, %rbx
    dec     %rbp
    jnz     1b
3:  call    processor_delay
    cli
    call    kernel_lock
    pop     %gs:CPU_STACK
    .irp name, r15, r14, r13, r12, rbp, rbx
    pop     %\name
    .endr
    sti
    ret

# processor_yield(): does the same as interrupts_wait without halting. The processors that wait for the kernel lock get it first.
.globl processor_yield
processor_yield:
    cli
    .irp name, rbx, rbp, r12, r13, r14, r15
    push    %\name
    .endr
    mov     %rsp, %gs:CPU_STACK
    unlock_kernel
    call    kernel_lock
    add     $48, %rsp
    sti
    ret

# calls_on(): makes the processor's syscall instruction run system_call_entry.
.globl calls_on
calls_on:
    mov     $0xC0000080, %ecx               # EFER: turn the instruction on
    rdmsr
    or      $1, %eax
    wrmsr
    mov     $0xC0000081, %ecx               # STAR: the segments either way
    xor     %eax, %eax
    mov     $((USER_DATA - 8) | 3) << 16 | CODE, %edx
    wrmsr
    lea     system_call_entry(%rip), %rax        # LSTAR: where it goes
    mov     %rax, %rdx
    shr     $32, %rdx
    mov     $0xC0000082, %ecx
    wrmsr
    mov     $0x44700, %eax                  # FMASK: flags it clears, interrupts among them
    xor     %edx, %edx
    mov     $0xC0000084, %ecx
    wrmsr
    ret

# Offsets in the page that keeps a process's registers while it isn't running. It starts with them in the order that
# the unwinder uses. After those are the address in the code, the flags, the end of its thread storage, and what
# fxsave saves.
.set STATE_STACK, 56
.set STATE_PLACE, 128
.set STATE_FLAGS, 136
.set STATE_THREAD, 144
.set STATE_FLOATING, 256

# user_mode_enter(state): runs a process from where it last stopped. While the process runs, interrupts and system calls
# use the stack below this point. The registers are on it for the collector too, as in interrupts_wait. This releases the
# kernel lock, and user_mode_left takes it again and returns to the caller of this.
.globl user_mode_enter
user_mode_enter:
    pushfq
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    cli
    mov     %rsp, %gs:CPU_STACK
    mov     %rsp, %gs:CPU_TASK + 4
    mov     %rdi, %gs:CPU_PROCESS_STATE
    movb    $0, %gs:CPU_IS_TO_LEAVE
    set_program_thread
    push    $USER_DATA | 3
    push    STATE_STACK(%rdi)
    push    STATE_FLAGS(%rdi)
    push    $USER_CODE | 3
    push    STATE_PLACE(%rdi)
    fxrstor64 STATE_FLOATING(%rdi)
    mov     (%rdi), %rax
    mov     8(%rdi), %rdx
    mov     16(%rdi), %rcx
    mov     24(%rdi), %rbx
    mov     32(%rdi), %rsi
    mov     48(%rdi), %rbp
    .irp n, 8, 9, 10, 11, 12, 13, 14, 15
    mov     \n * 8(%rdi), %r\n
    .endr
    mov     40(%rdi), %rdi
    unlock_kernel
    swapgs
    iretq

# user_mode_leave(): terminates the running process once the kernel has finished what it is doing for it.
# user_mode_enter then returns, and can be called again.
.globl user_mode_leave
user_mode_leave:
    movb    $1, %gs:CPU_IS_TO_LEAVE
    ret

# user_mode_stay(): forgets that user_mode_leave ran. user_mode_leave also wakes a processor that has nothing to do, so
# call this before looking for something.
.globl user_mode_stay
user_mode_stay:
    movb    $0, %gs:CPU_IS_TO_LEAVE
    ret

# int user_mode_is_leaving(): returns 1 if user_mode_leave has run since then, or 0.
.globl user_mode_is_leaving
user_mode_is_leaving:
    movzbl  %gs:CPU_IS_TO_LEAVE, %eax
    ret

# Saves the process's registers, and returns from user_mode_enter. All the registers are the process's, except for the
# stack pointer, which is at the values that iretq would use to return to the process. Interrupts are off, and gs is the
# kernel's. A system call or a fault already has the kernel lock.
user_mode_left:
    push    %rax
    mov     %gs:CPU_PROCESS_STATE, %rax
    mov     %rdx, 8(%rax)
    mov     %rcx, 16(%rax)
    mov     %rbx, 24(%rax)
    mov     %rsi, 32(%rax)
    mov     %rdi, 40(%rax)
    mov     %rbp, 48(%rax)
    .irp n, 8, 9, 10, 11, 12, 13, 14, 15
    mov     %r\n, \n * 8(%rax)
    .endr
    pop     (%rax)
    pop     STATE_PLACE(%rax)
    add     $8, %rsp
    pop     STATE_FLAGS(%rax)
    pop     STATE_STACK(%rax)
    fxsave64 STATE_FLOATING(%rax)

    cld
    ldmxcsr default_mode(%rip)
    set_kernel_thread
    mov     %gs:CPU_STACK, %rsp
    cmpb    $0, %gs:CPU_HAS_LOCK
    jne     1f
    call    kernel_lock
1:  pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    popfq
    ret

# process_state_new(state, start, stack, arguments, length, thread): prepares to run a process for the first time. It
# gets arguments in rdi and length in rsi. The page at state is zeroed, so the process's other registers don't have
# any values from the kernel.
.globl process_state_new
process_state_new:
    mov     %rsi, STATE_PLACE(%rdi)
    mov     %rdx, STATE_STACK(%rdi)
    mov     %rcx, 40(%rdi)
    mov     %r8, 32(%rdi)
    mov     %r9, STATE_THREAD(%rdi)
    movq    $0x202, STATE_FLAGS(%rdi)       # interrupts on
    movw    $0x37F, STATE_FLOATING(%rdi)    # as fninit has it
    mov     default_mode(%rip), %eax
    mov     %eax, STATE_FLOATING + 24(%rdi)
    ret

# Handles a system call. The number is in rax, and up to three arguments are in rdi, rsi and rdx. The result is in
# rax. The syscall instruction changes rcx and r11. All the other registers stay the same.
system_call_entry:
    swapgs
    mov     %rsp, %gs:CPU_PROCESS_STACK
    mov     %gs:CPU_STACK, %rsp
    push    %gs:CPU_PROCESS_STACK
    push    %rcx
    push    %r11
    push    %rdi
    push    %rsi
    push    %rdx
    push    %r8
    push    %r9
    push    %r10
    push    %rbx
    mov     %rsp, %rbx
    sub     $512, %rsp
    and     $-16, %rsp
    fxsave64 (%rsp)
    ldmxcsr default_mode(%rip)
    mov     %rcx, %r8
    mov     %rdx, %r9
    mov     %rax, %r10
    call    kernel_lock
    set_kernel_thread
    sti
    mov     %r9, %rcx
    mov     %rsi, %rdx
    mov     %rdi, %rsi
    mov     %r10, %rdi
    call    handle_system_call
    cli
    mov     %rax, %r8
    set_program_thread
    mov     %r8, %rax
    fxrstor64 (%rsp)
    mov     %rbx, %rsp
    pop     %rbx
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %rdx
    pop     %rsi
    pop     %rdi
    pop     %r11
    pop     %rcx
    cmpb    $0, %gs:CPU_IS_TO_LEAVE
    jne     1f
    unlock_kernel
    pop     %rsp
    swapgs
    sysretq

    # user_mode_left expects the stack to have what an interrupt leaves there.
1:  push    $USER_DATA | 3
    push    8(%rsp)
    push    %r11
    push    $USER_CODE | 3
    push    %rcx
    jmp     user_mode_left

# word timestamp(): returns the processor's count of cycles.
.globl timestamp
timestamp:
    rdtsc
    shl     $32, %rdx
    or      %rdx, %rax
    ret

# word model_register(number) reads a model-specific register, and model_register_set(number, value) writes one.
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

# word machine_fault_address(): returns the address whose use caused the last page fault.
.globl machine_fault_address
machine_fault_address:
    mov     %cr2, %rax
    ret

.section .data
# Each processor has a copy of this, with the address of its own task segment.
.balign 16
segments:
    .quad   0
    .quad   0x00AF9A000000FFFF              # code
    .quad   0x00CF92000000FFFF              # data
    .quad   0x00CFF2000000FFFF              # a process's data
    .quad   0x00AFFA000000FFFF              # a process's code
    .quad   0x0000890000000067              # the task segment, 104 bytes long
    .quad   0
segments_end:

.globl default_mode
default_mode:
    .long   0x1F80                          # no floating point operation is a fault

.section .bss

.balign 16
handlers:
    .skip   256 * 16
    .skip   16384
.balign 16
fault_stack_top:
