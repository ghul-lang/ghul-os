# Where a process starts, and how it makes system calls. The kernel gives it a stack, and starts it with the address
# of its arguments in rdi and their length in rsi.

.section .text
.globl _start
_start:
    and     $-16, %rsp
    mov     %rsp, stack_high(%rip)
    call    program_start
    call    program_prepares
    call    "$ghul_entry"
    mov     %eax, %ebx
finish:
    call    "$ghul_exit_sweep"
    call    program_end
    mov     %ebx, %edi

# machine_stop(status): ends the process.
.globl machine_stop
machine_stop:
    mov     $0x202, %eax
    syscall
    ud2

# $ghul_host_exit(status): ends the process, from any function in it.
.globl "$ghul_host_exit"
"$ghul_host_exit":
    mov     %edi, %ebx
    and     $-16, %rsp
    jmp     finish

# word system_call(number, a, b, c): makes a system call. The syscall instruction changes rcx and r11.
.globl system_call
system_call:
    mov     %rdi, %rax
    mov     %rsi, %rdi
    mov     %rdx, %rsi
    mov     %rcx, %rdx
    syscall
    ret

# int program_call_address(address): calls the code at address, without any arguments.
.globl program_call_address
program_call_address:
    jmp     *%rdi

.macro address name, symbol
.globl \name
\name:
    lea     \symbol(%rip), %rax
    ret
.endm

# Functions that return addresses in the process, from symbols that ghul-link defines. The process starts with its
# headers. The code comes after the data that can only be read.
address machine_image_start, __ehdr_start
address machine_code_start, __ehdr_start
address machine_code_end, etext
address machine_call_table, __eh_frame_hdr_start
address machine_throw_null_reference, null_reference_used

# Processes don't have environment variables, so these return 0.
.irp name, environment_count, environment_name, environment_lookup
.globl "$ghul_host_\name"
"$ghul_host_\name":
.endr
    xor     %eax, %eax
    ret

# These are in program/program.ghul.
.irp name, argument_count, argument
.globl "$ghul_host_\name"
"$ghul_host_\name":
    jmp     host_\name
.endr

# Does nothing. windows/opens.ghul has one that prepares ghul-gui.
.weak program_prepares
program_prepares:
    ret

# Returns 0, as this process can't show pictures. library/shows.ghul has one that can.
.weak program_shows_picture
program_shows_picture:
    xor     %eax, %eax
    ret

# This is in program/console.ghul.
.globl "$ghul_host_is_terminal"
"$ghul_host_is_terminal":
    jmp     host_is_terminal

# These are in program/events.ghul, which can't export a name with a $.
.irp name, condition_wait, sleep
.globl "$ghul_host_\name"
"$ghul_host_\name":
    jmp     host_\name
.endr
.globl "$ghul_host_monotonic_milliseconds"
"$ghul_host_monotonic_milliseconds":
    jmp     host_milliseconds

# Returns milliseconds since the start of 1970.
.globl "$ghul_host_wall_clock_milliseconds"
"$ghul_host_wall_clock_milliseconds":
    jmp     host_date

# The collector looks for references in the stack, up to this address.
.globl "$libghul_stack_high"
"$libghul_stack_high":
    mov     stack_high(%rip), %rax
    ret

.section .bss
.balign 8
stack_high:
    .skip   8
