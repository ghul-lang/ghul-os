# The entry points of libghul that compiled ghūl code refers to, for the
# kernel or a program, with one thread. Those that can't work stop it, and name what was asked for and
# where. The collector in ghūl's core library defines the ones that
# allocate. What this is linked with has the functions named host_, to write and to give
# the collector memory. PROGRAM is defined for a program, which can't stop interrupts.

.macro stub name
.globl "\name"
"\name":
.endm

.macro refuse name, text
.section .rodata
9:  .asciz  "\text"
.section .text
.globl "\name"
"\name":
    lea     9b(%rip), %rdi
    jmp     refused
.endm

.section .text

# At a function's entry, makes a block on the stack of the registers its caller will
# have when it returns, in the order the unwinder has them. The ones a call can change
# are left out. Two more words follow: the first argument, and the flags. Interrupts are
# off afterwards. BLOCK is its size, with a word to keep the stack aligned.
.set BLOCK, 152
.macro capture
    pushfq
    .ifndef PROGRAM
    cli
    .endif
    sub     $BLOCK - 8, %rsp
    mov     %rbx, 24(%rsp)
    mov     %rbp, 48(%rsp)
    mov     %r12, 96(%rsp)
    mov     %r13, 104(%rsp)
    mov     %r14, 112(%rsp)
    mov     %r15, 120(%rsp)
    lea     BLOCK + 8(%rsp), %rax
    mov     %rax, 56(%rsp)
    mov     BLOCK(%rsp), %rax
    mov     %rax, 128(%rsp)
    mov     %rdi, 136(%rsp)
.endm

# At the entry of a function that can't work, with its text in rdi. ghul-llvm has code that must
# not allocate call the second name when a check in it fails, since that can't throw.
.globl "$ghul_stop"
"$ghul_stop":
refused:
    capture
    mov     %rsp, %rsi
    call    host_refused
    ud2

.globl machine_write_calls
machine_write_calls:
    capture
    mov     %rsp, %rdi
    call    host_write_calls
    add     $BLOCK - 8, %rsp
    popfq
    ret

stub $ghul_throw
    capture
    mov     %rsp, %rdi
    call    host_throw
    ud2

# What the code that handles an exception is given is the exception.
stub $ghul_caught
    mov     %rdi, %rax
    ret

stub $ghul_throw_null_reference
    .cfi_startproc
    push    %rax
    .cfi_def_cfa_offset 16
    call    "$ghul_make_null_reference"
    mov     %rax, %rdi
    call    "$ghul_throw"
    ud2
    .cfi_endproc

# Where a function that used a null reference is made to call. The stack can be at any
# multiple of 8.
null_reference_used:
    .cfi_startproc
    push    %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    mov     %rsp, %rbp
    .cfi_def_cfa_register %rbp
    and     $-16, %rsp
    call    "$ghul_throw_null_reference"
    ud2
    .cfi_endproc
.globl null_reference_used

# machine_copy(from, to, length)
.globl machine_copy
machine_copy:
    .cfi_startproc
    xchg    %rdi, %rsi
    mov     %rdx, %rcx
    rep movsb
    ret
    .cfi_endproc

# machine_enter(registers, place, exception, flags)
.globl machine_enter
machine_enter:
    mov     24(%rdi), %rbx
    mov     48(%rdi), %rbp
    mov     96(%rdi), %r12
    mov     104(%rdi), %r13
    mov     112(%rdi), %r14
    mov     120(%rdi), %r15
    mov     56(%rdi), %rsp
    push    %rsi
    push    %rcx
    mov     %rdx, %rax
    mov     $1, %edx
    popfq
    ret

# What the collector asks of the C library. It looks for two things in the environment.
# COLLECT_EVERY is what build.sh sets. GHUL_HEAP_TARGET_MB is how far the heap can grow before
# it is collected: HEAP_PERCENT of the memory that the program can have, or 0 for the
# collector's own choice, which collects much more often.
.ifndef HEAP_PERCENT
.set HEAP_PERCENT, 0
.endif
.globl getenv
getenv:
    cmpb    $'G', (%rdi)
    je      1f
    lea     collect_every(%rip), %rax
    ret
1:  sub     $8, %rsp
    call    host_memory_allowed
    add     $8, %rsp
    shr     $20, %rax
    imul    $HEAP_PERCENT, %rax, %rax
    mov     $100, %ecx
    xor     %edx, %edx
    div     %rcx

    # In decimal, from its last digit.
    lea     heap_target_end(%rip), %rdi
    mov     $10, %ecx
2:  xor     %edx, %edx
    div     %rcx
    add     $'0', %edx
    dec     %rdi
    mov     %dl, (%rdi)
    test    %rax, %rax
    jne     2b
    mov     %rdi, %rax
    ret
.section .rodata
collect_every:
    .byte   '0' + COLLECT_EVERY, 0
.section .data
    .fill   20, 1, 0
heap_target_end:
    .byte   0
.section .text

.globl mmap
mmap:
    jmp     host_take

.globl munmap
munmap:
    jmp     host_give_back

# getrlimit(resource, limit): how many bytes the collector can expect to have, which decides how
# many it allocates before it first collects. It is the same for each of the resources.
#
# With more than a quarter of this in use, the collector collects after every few megabytes. A program with STAYS
# is to collect rarely, so this says four times what it has. It can then run out of memory that collecting would have freed.
.globl getrlimit
getrlimit:
    push    %rsi
    call    host_memory_allowed
    pop     %rsi
.ifdef STAYS
    shl     $2, %rax
.endif
    mov     %rax, (%rsi)
    xor     %eax, %eax
    ret

stub $libghul_out_of_memory
    jmp     host_out_of_memory

# From here to the next comment is what the collector asks of threads.
# There is one: where its lists of free cells are, and where its stack is. The collector reads the
# first three words of a record, and the second only while that thread is stopped.
.section .tbss, "awT", @nobits
.balign 8
.globl "$libghul_thread_cells"
.type "$libghul_thread_cells", @tls_object
"$libghul_thread_cells":
    .skip   8
.section .bss
.balign 8
thread:
    .skip   24
.section .text

stub $libghul_threads_begin
    mov     %rdi, %fs:"$libghul_thread_cells"@tpoff
    mov     %rdi, thread(%rip)
    sub     $8, %rsp
    call    "$libghul_stack_high"
    add     $8, %rsp
    mov     %rax, thread + 16(%rip)
    ret

# word $libghul_threads_next(record): the first for 0, and 0 after the last.
stub $libghul_threads_next
    test    %rdi, %rdi
    jnz     1f
stub $libghul_threads_current
    lea     thread(%rip), %rax
    ret
1:  xor     %eax, %eax
    ret

stub $libghul_threads_unmap
    jmp     munmap

stub $libghul_heap_lock
stub $libghul_heap_unlock
stub $libghul_threads_stop
stub $libghul_threads_resume
stub $libghul_threads_before_fork
stub $libghul_threads_after_fork
    ret

# The collector marks on this thread alone, so it is told that it can start no others.
stub $libghul_marking_start
    mov     $1, %eax
    ret
stub $libghul_marking_begin
    ret
stub $libghul_marking_share
stub $libghul_marking_take
    xor     %eax, %eax
    ret

# What is exported calls the first of these when it is entered, and gives what it gets to the
# second when it ends. 0 is for a thread that the collector knows.
stub $libghul_thread_enter
    xor     %eax, %eax
stub $libghul_thread_leave
    ret

.irp name, new, start, join, register
refuse $libghul_thread_\name, "another thread was used"
.endr

# The compiler and ghul-llvm agree on what these mean, and nothing calls them.
stub $ghul_abi_4
stub $ghul_own_main

# The runtime is started before any ghūl code runs, and nothing calls in from another
# thread.
stub $libghul_start
    ret
# $ghul_static_init(state, initializer): the state is 0 before the initializer runs, 1
# while it does and 2 after. If it throws, the state is 0 again, so that the next use of
# the field runs it again.
stub $ghul_static_init
    .cfi_startproc
    .cfi_personality 0x1B, "$ghul_personality"
    .cfi_lsda 0x1B, static_init_pads
    cmpl    $0, (%rdi)
    jne     1f
    push    %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    mov     %rdi, %rbx
    movl    $1, (%rbx)
static_init_call:
    call    *%rsi
static_init_called:
    movl    $2, (%rbx)
    pop     %rbx
    .cfi_def_cfa_offset 8
    .cfi_restore %rbx
1:  ret
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
static_init_pad:
    movl    $0, (%rbx)
    mov     %rax, %rdi
    call    "$ghul_throw"
    ud2
    .cfi_endproc

# One call, and where to go if it throws, as LLVM writes it for its own functions.
.section .gcc_except_table, "a"
static_init_pads:
    .byte   0xFF, 0xFF, 1
    .uleb128 2f - 1f
1:  .uleb128 static_init_call - "$ghul_static_init"
    .uleb128 static_init_called - static_init_call
    .uleb128 static_init_pad - "$ghul_static_init"
    .uleb128 0
2:
.section .text

# There is one thread, so a lock is always free, and nothing is told that a condition holds.
stub $ghul_host_mutex_new
stub $ghul_host_condition_new
    lea     mutex(%rip), %rax
    ret
stub $ghul_host_mutex_lock
stub $ghul_host_mutex_unlock
stub $ghul_host_condition_signal
stub $ghul_host_thread_id
    mov     $1, %eax
    ret

# What the program keeps for the thread it is on: an object, so it is held in a block the
# collector looks in.
stub $ghul_host_thread_state
    mov     thread_state(%rip), %rax
    mov     (%rax), %rax
    ret
stub $ghul_host_thread_set_state
    mov     thread_state(%rip), %rax
    mov     %rdi, (%rax)
    ret

.globl machine_start_collector
machine_start_collector:
    push    %rax
    call    "$libghul_collector_start"
    mov     $8, %edi
    call    "$libghul_collector_alloc_root"
    mov     %rax, thread_state(%rip)
    pop     %rax
    ret

stub $ghul_host_math_sqrt
    sqrtsd  %xmm0, %xmm0
    ret

# double round(double): `value` without its fraction, then with 1 added or taken away if that is on the wrong side of it. One too large for a word has no
# fraction. The sign stays, for zero.
.macro rounds name, when, by
stub $ghul_host_math_\name
    cvttsd2si %xmm0, %rax
    movabs  $0x8000000000000000, %rcx
    cmp     %rcx, %rax
    je      9f
    cvtsi2sd %rax, %xmm1
    .ifnb \when
    ucomisd %xmm0, %xmm1
    \when  8f
    add     $\by, %rax
    cvtsi2sd %rax, %xmm1
8:
    .endif
    movq    %rcx, %xmm2
    andpd   %xmm2, %xmm0
    orpd    %xmm1, %xmm0
9:  ret
.endm

rounds truncate
rounds floor, jbe, -1
rounds ceiling, jae, 1

# int $ghul_identity_hash(object). An object doesn't move, so its address identifies it. The
# addresses of objects of one size are alike in their low bits, so they are mixed as MurmurHash3
# does it.
stub $ghul_identity_hash
    movabs  $0xff51afd7ed558ccd, %rcx
    movabs  $0xc4ceb9fe1a85ec53, %rdx
    .irp by, %rcx, %rdx
    mov     %rdi, %rax
    shr     $33, %rax
    xor     %rax, %rdi
    imul    \by, %rdi
    .endr
    mov     %rdi, %rax
    shr     $33, %rax
    xor     %rdi, %rax
    ret

# $ghul_host_write(units, count, stream)
stub $ghul_host_write
    jmp     host_write

# A call from ghūl to foreign code. The collector needs to know nothing about it.
stub $ghul_foreign_call_begin
stub $ghul_foreign_call_end
    xor     %eax, %eax
    ret

# The tables of calls name this, but common/unwinder.ghul doesn't use it.
refuse $ghul_personality, "the C library's unwinder was used"

# Called only when an exception reaches a function that was called from outside ghūl.
.ifndef PROGRAM
refuse $ghul_host_exit, "an exception left ghūl"
.endif

# Comparing and writing any value reaches these. A program has the arithmetic in bigint/, and the kernel
# has none.
.irp name, add, and, bit_length, compare, divide, equals, fits_long, from_double, from_long, from_ulong, gcd, hash, is_integer_text, mod_pow, multiply, negate, not, or, parse, pow, remainder, shift_left, shift_right, subtract, to_double, to_hex, to_long, to_string, xor
.ifdef PROGRAM
stub $ghul_host_bigint_\name
    jmp     bigint_\name
.else
refuse $ghul_host_bigint_\name, "the kernel used a bigint, which there is no arithmetic for here"
.endif
.endr

# The text that goes with that. common/exceptions.ghul writes its own. A program with library/ has
# another that writes files too.
.weak write
write:
    mov     %rdx, %rax
    ret


.section .bss
.globl "$ghul_threads_started"
"$ghul_threads_started":
    .skip   1
mutex:
    .skip   1
.balign 8
thread_state:
    .skip   8

# What compiled code expects of the C library whatever it does.
.section .text
.globl memset
memset:
    mov     %rdi, %r8
    mov     %esi, %eax
    mov     %rdx, %rcx
    rep stosb
    mov     %r8, %rax
    ret

.globl memcpy
memcpy:
    mov     %rdi, %rax
    mov     %rdx, %rcx
    rep movsb
    ret

.globl memcmp
.globl bcmp
bcmp:
memcmp:
    mov     %rdx, %rcx
    xor     %eax, %eax
    cmp     %eax, %eax
    repe cmpsb
    je      1f
    movzbl  -1(%rdi), %eax
    movzbl  -1(%rsi), %ecx
    sub     %ecx, %eax
1:  ret
