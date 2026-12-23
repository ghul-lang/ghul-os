# The entry points of libghul that compiled ghūl code refers to, for a kernel with
# one thread and no exceptions. Those that can't work stop the kernel, and name what was
# asked for and where. The collector in ghūl's core library defines the ones that
# allocate, and asks for its memory in src/memory.ghul.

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

# At the entry of a function that can't work, with its text in rdi.
refused:
    mov     (%rsp), %rsi
    lea     8(%rsp), %rdx
    and     $-16, %rsp
    call    kernel_refused
    ud2

# What the collector asks of the C library. COLLECT_EVERY, which build.sh sets, is the
# only thing it looks for in the environment.
.globl getenv
getenv:
    lea     collect_every(%rip), %rax
    ret
.section .rodata
collect_every:
    .byte   '0' + COLLECT_EVERY, 0
.section .text

.globl mmap
mmap:
    jmp     kernel_take

.globl munmap
munmap:
    jmp     kernel_give_back

stub $libghul_out_of_memory
    jmp     kernel_out_of_memory

# The collector refuses a call into ghūl from a thread other than the one that started
# it. The kernel is called before it is started, when it takes that thread to be 0.
.globl pthread_self
pthread_self:
    xor     %eax, %eax
    ret

# The compiler and ghul-llvm agree on what these mean, and nothing calls them.
stub $ghul_abi_4
stub $ghul_own_main

# The runtime is started before any ghūl code runs, and nothing calls in from another
# thread.
stub $libghul_start
    ret
# $ghul_static_init(state, initializer): the state is 0 before the initializer runs, 1
# while it does and 2 after.
stub $ghul_static_init
    cmpl    $0, (%rdi)
    jne     1f
    push    %rbx
    mov     %rdi, %rbx
    movl    $1, (%rbx)
    call    *%rsi
    movl    $2, (%rbx)
    pop     %rbx
1:  ret

# There is one thread, so a lock is always free.
stub $ghul_host_mutex_new
    lea     mutex(%rip), %rax
    ret
stub $ghul_host_mutex_lock
stub $ghul_host_mutex_unlock
stub $ghul_host_thread_id
    mov     $1, %eax
    ret

# What the program keeps for the thread it is on.
stub $ghul_host_thread_state
    mov     thread_state(%rip), %rax
    ret
stub $ghul_host_thread_set_state
    mov     %rdi, thread_state(%rip)
    ret

stub $ghul_host_math_sqrt
    sqrtsd  %xmm0, %xmm0
    ret

# $ghul_host_write(units, count, stream)
stub $ghul_host_write
    jmp     kernel_write

# A call from ghūl to foreign code. The collector needs to know nothing about it.
stub $ghul_foreign_call_begin
stub $ghul_foreign_call_end
    xor     %eax, %eax
    ret

refuse $ghul_throw_null_reference, "a null reference was used"
refuse $ghul_throw, "an exception was thrown"
refuse $ghul_caught, "an exception was caught"
refuse $ghul_personality, "the stack was unwound"
refuse $ghul_host_exit, "the program ended"
refuse $libghul_refuse_foreign_thread, "another thread called ghūl"
refuse write, "the C library's write was called"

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
