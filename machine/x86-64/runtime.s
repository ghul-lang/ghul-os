# The entry points of libghul that compiled ghūl code refers to, for a kernel with
# one thread, no heap and no exceptions. Those that can't work stop the kernel and
# name what was asked for.

.macro stub name
.globl "\name"
"\name":
.endm

.macro refuse name, text
.section .rodata
9:  .asciz  "\r\nkernel stopped: \text\r\n"
.section .text
.globl "\name"
"\name":
    lea     9b(%rip), %rdi
    jmp     machine_panic
.endm

.section .text

# A call between ghūl and foreign code tells the collector about it. There is none.
stub $ghul_foreign_enter
stub $ghul_foreign_leave
stub $ghul_foreign_call_begin
stub $ghul_foreign_call_end
    xor     %eax, %eax
    ret

refuse $ghul_throw_null_reference, "a null reference was used"
refuse $ghul_throw, "an exception was thrown"
refuse $ghul_caught, "an exception was caught"
refuse $ghul_personality, "the stack was unwound"
refuse $ghul_host_exit, "the program ended"
refuse $ghul_host_write, "the runtime wrote to a file"
refuse write, "the C library's write was called"

.section .bss
.globl "$ghul_threads_started"
"$ghul_threads_started":
    .skip   1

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
