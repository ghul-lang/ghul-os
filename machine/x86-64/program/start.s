# Where a program starts, on the stack the kernel gave it, with the address of its arguments in
# rdi and their length in rsi, and its kernel calls.

.section .text
.globl _start
_start:
    and     $-16, %rsp
    mov     %rsp, stack_high(%rip)
    call    program_start
    call    "$ghul_entry"
    mov     %eax, %ebx
finish:
    call    "$ghul_exit_sweep"
    call    program_end
    mov     %ebx, %edi

# machine_stop(status): ends the program.
.globl machine_stop
machine_stop:
    mov     $0x202, %eax
    syscall
    ud2

# $ghul_host_exit(status): ends the program from anywhere in it.
.globl "$ghul_host_exit"
"$ghul_host_exit":
    mov     %edi, %ebx
    and     $-16, %rsp
    jmp     finish

# word program_kernel_call(number, a, b, c). The instruction overwrites rcx and r11.
.globl program_kernel_call
program_kernel_call:
    mov     %rdi, %rax
    mov     %rsi, %rdi
    mov     %rdx, %rsi
    mov     %rcx, %rdx
    syscall
    ret

# int program_call_address(address): calls the code there, which nothing is passed to.
.globl program_call_address
program_call_address:
    jmp     *%rdi

.macro address name, symbol
.globl \name
\name:
    lea     \symbol(%rip), %rax
    ret
.endm

# ghul-link defines these. The headers come first and the code after what is only read.
address machine_image_start, __ehdr_start
address machine_code_start, __ehdr_start
address machine_code_end, etext
address machine_call_table, __eh_frame_hdr_start
address machine_throw_null_reference, null_reference_used

# There is no environment.
.irp name, environment_count, environment_name, environment_lookup
.globl "$ghul_host_\name"
"$ghul_host_\name":
.endr
    xor     %eax, %eax
    ret

# program/program.ghul has these.
.irp name, argument_count, argument
.globl "$ghul_host_\name"
"$ghul_host_\name":
    jmp     host_\name
.endr

# program/events.ghul has these. A name with a $ can't be written there.
.irp name, condition_wait, sleep
.globl "$ghul_host_\name"
"$ghul_host_\name":
    jmp     host_\name
.endr
.globl "$ghul_host_monotonic_milliseconds"
"$ghul_host_monotonic_milliseconds":
    jmp     host_milliseconds

# The collector reads the stack up to here. Nothing above it holds a reference.
.globl "$libghul_stack_high"
"$libghul_stack_high":
    mov     stack_high(%rip), %rax
    ret

.section .bss
.balign 8
stack_high:
    .skip   8
