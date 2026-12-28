# Starts the other processors, and stops them. A processor starts in 16-bit mode at an address below 1 MB, so
# processors_prepare copies some code there, which changes to 64-bit mode and continues at processor_begin.

.include "machine/x86-64/processor.inc"

.section .rodata

# The code for the low page. Every address in it is an offset from its start, because the processor's segment starts at
# the page. processors_prepare fills in the addresses that need all of their bits.
.balign 16
low_code:
.code16
    cli
    cld
    mov     %cs, %ax
    mov     %ax, %ds
    lgdtl   low_table_at - low_code
    mov     $0x20, %eax                     # 64-bit page tables
    mov     %eax, %cr4
    mov     low_root - low_code, %eax
    mov     %eax, %cr3
    mov     $0xC0000080, %ecx               # EFER: 64-bit mode, and the not-executable flag
    rdmsr
    or      $0x900, %eax
    wrmsr
    mov     $0x80010033, %eax               # paging, write protection, the coprocessor, and protected mode
    mov     %eax, %cr0
    ljmpl   *(low_far - low_code)

.code64
low_64:
    jmp     *low_next(%rip)

.balign 8
low_far:
    .long   low_64 - low_code
    .word   8
.balign 8
low_next:
    .quad   0
low_root:
    .long   0
low_table_at:
    .word   low_table_end - low_table - 1
    .long   low_table - low_code

# The processor would set the lowest bit of the fifth byte when it uses this, but it can't write to the page then.
.balign 8
low_table:
    .quad   0
    .quad   0x00AF9B000000FFFF              # code
low_table_end:
low_code_end:

.section .text

# processors_prepare(pages, controller, id): copies the code to the first of two pages below 1 MB, and the top level of
# the page tables that are in use to the second. A processor can only use page tables below 4 GB before it is in 64-bit
# mode. `controller` is the address of the interrupt controller's registers, or 0 if they are model-specific registers,
# and `id` is this processor's own number.
.globl processors_prepare
processors_prepare:
    mov     %rsi, controller_at(%rip)
    mov     %edx, first_processor + CPU_ID(%rip)
    mov     %rdi, %r8
    lea     low_code(%rip), %rsi
    mov     $low_code_end - low_code, %ecx
    rep movsb

    lea     4096(%r8), %rdi
    mov     %edi, low_root - low_code(%r8)
    add     %r8d, low_far - low_code(%r8)
    add     %r8d, low_table_at + 2 - low_code(%r8)
    lea     processor_begin(%rip), %rax
    mov     %rax, low_next - low_code(%r8)

    mov     %cr3, %rsi
    mov     %rsi, first_cr3(%rip)
    mov     $512, %ecx
    rep movsq
    mov     %cr0, %rax
    mov     %rax, first_cr0(%rip)
    mov     %cr4, %rax
    mov     %rax, first_cr4(%rip)
    ret

# word processor_new(memory, cells, id): sets up the memory for a processor, and adds it to the collector's list.
# Returns the address of the word for its Processors.PROCESSOR.
.globl processor_new
processor_new:
    lea     4096 + STACK_LENGTH + FAULT_STACK_LENGTH(%rdi), %rax
    mov     %rdi, CPU_STACK_GUARD(%rax)
    add     $4096 + STACK_LENGTH, %rdi
    mov     %rdi, CPU_STACK_END(%rax)
    mov     %rdi, CPU_STACK(%rax)
    mov     %rsi, CPU_CELLS(%rax)
    mov     %edx, CPU_ID(%rax)
    mov     first_processor + CPU_NEXT(%rip), %rcx
    mov     %rcx, CPU_NEXT(%rax)
    lea     CPU_RECORD(%rax), %rcx
    mov     %rcx, first_processor + CPU_NEXT(%rip)
    add     $CPU_OBJECT, %rax
    ret

# processor_offer(processor): gives a processor from processor_new to the next one that starts. processor_offer(0) takes
# it back, and returns 0 if a processor has already taken it.
.globl processor_offer
processor_offer:
    mov     %rdi, %rax
    xchg    %rax, offered(%rip)
    ret

# word processor_started_at(processor): returns the processor's count of cycles when it started, or 0.
.globl processor_started_at
processor_started_at:
    mov     CPU_STARTED_AT - CPU_OBJECT(%rdi), %rax
    ret

# Where the code in the low page continues. The processor uses the first one's settings from here on. It asks for the
# kernel lock before it says that it has started. The first processor can then wait for it by letting others have the
# lock.
processor_begin:
    mov     first_cr3(%rip), %rax
    mov     %rax, %cr3
    mov     first_cr4(%rip), %rax
    mov     %rax, %cr4
    mov     first_cr0(%rip), %rax
    mov     %rax, %cr0
    xor     %ebx, %ebx
    xchg    %rbx, offered(%rip)
    test    %rbx, %rbx
    jz      halt
    sub     $CPU_OBJECT, %rbx
    mov     CPU_STACK_END(%rbx), %rsp
    xor     %ebp, %ebp
    fninit
    ldmxcsr default_mode(%rip)
    mov     %rbx, %rdi
    mov     %rbx, %rsi                      # the stack for faults ends where the data starts
    call    processor_on
    mov     %gs:CPU_CELLS, %rax
    mov     %rax, %fs:"$libghul_thread_cells"@tpoff
    call    calls_on
    call    page_tables_join_writes

    mov     $1, %ebp
    lock xadd %ebp, lock_next(%rip)
    rdtsc
    shl     $32, %rdx
    or      %rdx, %rax
    mov     %rax, CPU_STARTED_AT(%rbx)
1:  cmp     %ebp, lock_serving(%rip)
    je      2f
    pause
    jmp     1b
2:  movb    $1, %gs:CPU_HAS_LOCK
    xor     %ebp, %ebp
    call    processor_main
    ud2

halt:
    cli
    hlt
    jmp     halt

# processor_interrupt(id): interrupts another processor. machine_interrupt then calls user_mode_leave there. Interrupt
# handlers can call this too, so nothing can come between the two writes.
.set WAKE, 65
.globl processor_interrupt
processor_interrupt:
    mov     $0x4000 | WAKE, %eax
    mov     controller_at(%rip), %rsi
    test    %rsi, %rsi
    jnz     1f
    mov     %edi, %edx
    mov     $0x830, %ecx
    mfence                                  # this wrmsr doesn't wait for earlier writes
    wrmsr
    ret
1:  pushfq
    cli
2:  testl   $0x1000, 0x300(%rsi)            # whether the last one is still being sent
    jz      3f
    pause
    jmp     2b
3:  shl     $24, %edi
    mov     %edi, 0x310(%rsi)
    mov     %eax, 0x300(%rsi)
    popfq
    ret

# processor_set_idle(id): says which processor an interrupt handler can wake, or -1 for none. This is a locked
# instruction, so what this processor reads afterwards is at least as new as what a handler wrote before it looked.
.globl processor_set_idle
processor_set_idle:
    inc     %edi
    xchg    %edi, idle(%rip)
    ret

# int processor_wake_idle(): interrupts that processor and returns 1, or returns 0 if there isn't one.
.globl processor_wake_idle
processor_wake_idle:
    mfence
    mov     idle(%rip), %edi
    dec     %edi
    js      1f
    call    processor_interrupt
    mov     $1, %eax
    ret
1:  xor     %eax, %eax
    ret

# processors_stop(): stops every other processor that has started, wherever it is. A second call does nothing. If two
# processors call this, only the first one returns. The kernel can also call this before it has any of its own data.
.globl processors_stop
processors_stop:
    lea     first_processor + CPU_RECORD(%rip), %rsi
    cmpq    $0, CPU_NEXT - CPU_RECORD(%rsi)
    je      4f
    mov     %gs:CPU_THREAD, %r8
    add     $CPU_RECORD - CPU_THREAD, %r8
    xor     %eax, %eax
    lock cmpxchg %r8, processor_that_stops(%rip)
    je      1f
    cmp     %r8, %rax
    jne     halt
    ret

1:  cmp     %r8, %rsi
    je      3f
    cmpq    $0, CPU_STARTED_AT - CPU_RECORD(%rsi)
    je      3f
    mov     CPU_ID - CPU_RECORD(%rsi), %edx
    mov     $0x4400, %eax                   # an NMI
    mov     controller_at(%rip), %rdi
    test    %rdi, %rdi
    jnz     2f
    mov     $0x830, %ecx
    wrmsr
    jmp     3f
2:  shl     $24, %edx
    mov     %edx, 0x310(%rdi)
    mov     %eax, 0x300(%rdi)
5:  pause
    testl   $0x1000, 0x300(%rdi)            # whether it is still being sent
    jnz     5b
3:  mov     CPU_NEXT - CPU_RECORD(%rsi), %rsi
    test    %rsi, %rsi
    jnz     1b
4:  ret

.section .bss
.balign 8
first_cr3:
    .skip   8
first_cr0:
    .skip   8
first_cr4:
    .skip   8
controller_at:
    .skip   8
offered:
    .skip   8
idle:
    .skip   8
.globl processor_that_stops
processor_that_stops:
    .skip   8
