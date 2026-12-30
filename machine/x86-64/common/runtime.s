# The functions that compiled ghūl code and its garbage collector call, for the kernel or a process, which have one
# thread each. On Linux, ghūl's native library and the C library have these. A function that can't work here reports
# its name and where it was called from, and stops.
#
# The collector defines the functions that allocate. The functions whose names start with host_ are in the kernel or
# the process library: they write text and get memory for the collector. PROGRAM is defined when this is built for a
# process, which can't turn interrupts off.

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

# Use this at the start of a function. It makes a block on the stack with the registers that the function's caller
# will have when it returns, in the order that the unwinder uses. It leaves out the registers that a call can change.
# After those are two more words: the function's first argument, and the flags. In the kernel, this turns interrupts
# off. BLOCK is the size of the block, with an extra word that keeps the stack aligned.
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

# Reports that a function isn't available, and stops. rdi has the address of the text. ghul-llvm compiles some code
# that must not allocate, and so can't throw an exception. If a check in that code fails, it calls $ghul_stop.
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

# Returns the exception, from what the code that handles it was passed. Here these are the same.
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

# A function that uses a null reference continues here, as if it had called this. The stack can be at any multiple of
# 8, so this aligns it.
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

# machine_copy(from, to, length): copies memory.
.globl machine_copy
machine_copy:
    .cfi_startproc
    xchg    %rdi, %rsi
    mov     %rdx, %rcx
    rep movsb
    ret
    .cfi_endproc

# machine_enter(registers, place, exception, flags): continues at place, with the exception and the registers that the
# code there expects.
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

# The functions of the C library that the collector calls. It asks getenv for two variables. COLLECT_EVERY is the
# setting from build.sh. GHUL_HEAP_TARGET_MB is how large the heap can get before the first collection. The process that
# started this one can choose that. Otherwise, this is HEAP_MB megabytes, or HEAP_PERCENT of the memory that the process
# can have, but not more than MAX_HEAP_MB. If they are all 0, the collector chooses, and collects much more often.
.ifndef HEAP_PERCENT
.set HEAP_PERCENT, 0
.endif
.ifndef HEAP_MB
.set HEAP_MB, 0
.endif
.ifndef MAX_HEAP_MB
.set MAX_HEAP_MB, 0
.endif
.globl getenv
getenv:
    cmpb    $'G', (%rdi)
    je      1f
    lea     collect_every(%rip), %rax
    ret
1:  sub     $8, %rsp
.ifdef PROGRAM
    # MEMORY_ALLOWED, for what the process that started this one chose.
    mov     $0x214, %edi
    mov     $3, %esi
    xor     %edx, %edx
    xor     %ecx, %ecx
    call    system_call
    shr     $20, %rax
    jne     3f
.endif
    call    host_memory_allowed
    shr     $20, %rax
    imul    $HEAP_PERCENT, %rax, %rax
    mov     $100, %ecx
    xor     %edx, %edx
    div     %rcx
.if MAX_HEAP_MB
    mov     $MAX_HEAP_MB, %ecx
    cmp     %rcx, %rax
    cmova   %rcx, %rax
.endif
.if HEAP_MB
    mov     $HEAP_MB, %eax
.endif
3:  add     $8, %rsp

    # Write the number in decimal, from its last digit.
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
    jmp     host_allocate

.globl munmap
munmap:
    jmp     host_free

# getrlimit(resource, limit): writes how many bytes the collector can expect to have. The collector uses this to
# decide how much to allocate before it first collects. The result is the same for each resource.
#
# Once more than a quarter of this is in use, the collector runs after every few megabytes. STAYS is defined for a
# process that keeps most of what it allocates, and so shouldn't collect often. The result is then four times what the
# process can really have. Such a process can run out of memory that a collection would have freed.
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

# The functions that the collector uses for threads, up to the refuse lines below. A process has only one thread. Its
# record has three words: the address of its lists of free cells, its stack pointer while it is stopped, which isn't
# used here, and the end of its stack. The kernel's versions of the first four are in processor.s.
.section .tbss, "awT", @nobits
.balign 8
.globl "$libghul_thread_cells"
.type "$libghul_thread_cells", @tls_object
"$libghul_thread_cells":
    .skip   8

.ifdef PROGRAM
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

# word $libghul_threads_next(record): returns the first record if record is 0, or 0 if there aren't any more.
stub $libghul_threads_next
    test    %rdi, %rdi
    jnz     1f
stub $libghul_threads_current
    lea     thread(%rip), %rax
    ret
1:  xor     %eax, %eax
    ret

stub $libghul_heap_lock
    ret
.endif
.section .text

stub $libghul_threads_unmap
    jmp     munmap

stub $libghul_heap_unlock
stub $libghul_threads_stop
stub $libghul_threads_resume
stub $libghul_threads_before_fork
stub $libghul_threads_after_fork
    ret

# The collector can use several threads to find what is in use. This tells it that it can't start any.
stub $libghul_marking_start
    mov     $1, %eax
    ret
stub $libghul_marking_begin
    ret
stub $libghul_marking_share
stub $libghul_marking_take
    xor     %eax, %eax
    ret

# An exported function calls the first of these when it starts, and passes the result to the second when it returns. 0
# means that the collector already knows about the thread.
stub $libghul_thread_enter
    xor     %eax, %eax
stub $libghul_thread_leave
    ret

.irp name, new, start, join, register
refuse $libghul_thread_\name, "another thread was used"
.endr

# Compiled code refers to these names so that it only links with a runtime that it works with. Nothing calls them.
stub $ghul_abi_4
stub $ghul_own_main

# The kernel or process has already started the runtime before any ghūl code runs, so this doesn't do anything.
stub $libghul_start
    ret
# $ghul_static_init(state, initializer): runs the initializer of a static field if it hasn't run yet. The state is 0
# before the initializer runs, 1 while it is running, and 2 after it. If it throws an exception, the state rolls back
# to 0, so the initializer runs again the next time that the field is used.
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

# The landing pads for $ghul_static_init, in the format that LLVM uses: one call, and where to continue if it throws
# an exception.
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

# Locks and condition variables. There is only one thread, so a lock is always free, and signalling a condition
# doesn't do anything.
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

# Gets and sets the object that the runtime library keeps for the current thread. It is in a block that the collector
# looks for references in.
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

# double name(double): rounds to a whole number. It converts the value to a word and back, which removes the fraction,
# then adds `by` if the result is on the wrong side of the value. A value that is too large for a word doesn't have a
# fraction, so it stays the same. The sign is kept, so that a negative value can round to -0.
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

# int $ghul_identity_hash(object): returns a hash of the object's address. Objects don't move, so the address
# identifies the object. The low bits of the addresses of objects of the same size are similar, so this mixes the bits
# in the same way as MurmurHash3.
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

# $ghul_host_write(units, count, stream): writes UTF-16 text to standard output or standard error.
stub $ghul_host_write
    jmp     host_write

# Compiled code calls these before and after a call to code that isn't ghūl. The collector doesn't need to know about
# those calls here.
stub $ghul_foreign_call_begin
stub $ghul_foreign_call_end
    xor     %eax, %eax
    ret

# The tables that the unwinder reads refer to this function, but `common/unwinder.ghul` doesn't call it.
refuse $ghul_personality, "the C library's unwinder was used"

# This is only called if an exception reaches a function that was called from outside ghūl.
.ifndef PROGRAM
refuse $ghul_host_exit, "an exception left ghūl"
.endif

# Code that compares or writes a value of any type refers to these functions. In a process, the code in bigint/
# implements them. The kernel doesn't support bigint.
.irp name, add, and, bit_length, compare, divide, equals, fits_long, from_double, from_long, from_ulong, gcd, hash, is_integer_text, mod_pow, multiply, negate, not, or, parse, pow, remainder, shift_left, shift_right, subtract, to_double, to_hex, to_long, to_string, xor
.ifdef PROGRAM
stub $ghul_host_bigint_\name
    jmp     bigint_\name
.else
refuse $ghul_host_bigint_\name, "the kernel used a bigint, which there is no arithmetic for here"
.endif
.endr

# The C function that writes to a file. The collector and the library write error messages with it. This version drops
# them, because `common/exceptions.ghul` writes its own. A process that uses library/ gets another version, which can
# write to files.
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

# Functions of the C library that compiled code can call at any time.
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
