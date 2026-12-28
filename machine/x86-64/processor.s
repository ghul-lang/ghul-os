# What each processor has of its own, and the big kernel lock.
#
# A processor takes the lock when it enters the kernel, and releases it when it returns to a process or halts. So only
# one processor at a time runs the kernel's code, and nearly all of that code can ignore the others. The exception is
# the handler for interrupts, which doesn't take the lock.
#
# A processor turns interrupts off while it waits for the lock. So the one that has the lock must never wait for
# another processor.

.include "machine/x86-64/processor.inc"

.section .text

# kernel_lock(): waits for the kernel lock, and takes it. Processors get it in the order that they asked. This changes
# rax and the flags. Interrupts must be off.
.globl kernel_lock
kernel_lock:
    mov     $1, %eax
    lock xadd %eax, lock_next(%rip)
    cmp     %eax, lock_serving(%rip)
    jne     1f
    movb    $1, %gs:CPU_HAS_LOCK
    ret

1:  push    %rcx
    push    %rdx
    mov     %eax, %ecx
    rdtsc
    shl     $32, %rdx
    or      %rdx, %rax
    push    %rax
2:  pause
    cmp     %ecx, lock_serving(%rip)
    jne     2b
    rdtsc
    shl     $32, %rdx
    or      %rdx, %rax
    pop     %rdx
    sub     %rdx, %rax
    add     %rax, %gs:CPU_LOCK_WAITED
    incq    %gs:CPU_LOCK_WAITS
    movb    $1, %gs:CPU_HAS_LOCK
    pop     %rdx
    pop     %rcx
    ret

# word processor_lock_waited(processor) and processor_lock_waits(processor): return how many cycles a processor has waited
# for the kernel lock, and how many times. `processor` is the address that processor_object returns on that processor.
.globl processor_lock_waited
processor_lock_waited:
    mov     CPU_LOCK_WAITED - CPU_OBJECT(%rdi), %rax
    ret

.globl processor_lock_waits
processor_lock_waits:
    mov     CPU_LOCK_WAITS - CPU_OBJECT(%rdi), %rax
    ret

# word processor_object(): returns the address of the word that refers to this processor's Processors.PROCESSOR.
.globl processor_object
processor_object:
    mov     %gs:CPU_THREAD, %rax
    add     $CPU_OBJECT - CPU_THREAD, %rax
    ret

.globl machine_stack_guard
machine_stack_guard:
    mov     %gs:CPU_STACK_GUARD, %rax
    ret

.globl machine_stack_end
machine_stack_end:
    mov     %gs:CPU_STACK_END, %rax
    ret

# The functions that the collector uses for threads. Each processor counts as a thread. While a processor doesn't have
# the kernel lock, the part of its stack that has references stays the same, so nothing has to be stopped.
.globl "$libghul_threads_begin"
"$libghul_threads_begin":
    mov     %rdi, %fs:"$libghul_thread_cells"@tpoff
    mov     %rdi, %gs:CPU_CELLS
    ret

# word $libghul_threads_next(record): returns the record after another, or the first if record is 0. Returns 0 if there
# aren't any more.
.globl "$libghul_threads_next"
"$libghul_threads_next":
    test    %rdi, %rdi
    jz      1f
    mov     CPU_NEXT - CPU_RECORD(%rdi), %rax
    ret
1:  lea     first_processor + CPU_RECORD(%rip), %rax
    ret

.globl "$libghul_threads_current"
"$libghul_threads_current":
    mov     %gs:CPU_THREAD, %rax
    add     $CPU_RECORD - CPU_THREAD, %rax
    ret

# The collector calls this before it changes the heap. The kernel lock already keeps other processors out, so this only
# checks that this processor has it.
.globl "$libghul_heap_lock"
"$libghul_heap_lock":
    cmpb    $0, %gs:CPU_HAS_LOCK
    je      1f
    ret
1:  lea     unlocked(%rip), %rdi
    jmp     "$ghul_stop"

.section .rodata
unlocked:
    .asciz  "the kernel's heap was used without the kernel lock"

.section .bss

# The number that the next processor to ask for the lock gets, and the number of the one that has it. The first
# processor has it when the kernel starts. They are 64 bytes apart, so that a processor that asks doesn't slow down the
# ones that wait.
.balign 64
.globl lock_next
lock_next:
    .skip   64
.globl lock_serving
lock_serving:
    .skip   64

.balign 64
.globl first_processor
first_processor:
    .skip   CPU_SIZE
