# Where the kernel starts. The firmware loads the image at any address, and calls start in 64-bit mode, with the
# image's handle in rcx and the address of the system table in rdx. This adjusts the addresses in the image for where
# it was loaded (its relocations), changes to the kernel's own stack, and calls kernel_main(image, system_table),
# which is `Kernel.main`.

.include "machine/x86-64/processor.inc"

.section .text
.globl start
start:
    mov     %rcx, %r12
    mov     %rdx, %r13

    lea     image_base(%rip), %rbx
    lea     relocations(%rip), %rsi
    lea     relocations_end(%rip), %rdi
1:  cmp     %rdi, %rsi
    jae     2f
    cmpl    $8, 8(%rsi)                 # R_X86_64_RELATIVE is the only kind the link leaves
    jne     3f
    mov     (%rsi), %rax
    mov     16(%rsi), %rcx
    add     %rbx, %rcx
    mov     %rcx, (%rbx, %rax)
    add     $24, %rsi
    jmp     1b

2:  lea     stack_top(%rip), %rsp
    xor     %ebp, %ebp
    mov     %r12, %rdi
    mov     %r13, %rsi
    call    kernel_main
    mov     $1, %edi
    jmp     machine_stop

3:  lea     bad_relocation(%rip), %rdi
    jmp     machine_panic

# word firmware_call(function, a, b, c, d, e): calls a function of the firmware, which takes its arguments as
# functions on Windows do. The registers that the kernel's code expects a call to keep are kept.
.globl firmware_call
firmware_call:
    .cfi_startproc
    push    %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    mov     %rsp, %rbp
    .cfi_def_cfa_register %rbp
    sub     $48, %rsp
    mov     %rdi, %rax
    mov     %r9, 32(%rsp)
    mov     %r8, %r9
    mov     %rcx, %r8
    mov     %rsi, %rcx
    call    *%rax
    leave
    .cfi_def_cfa %rsp, 8
    ret
    .cfi_endproc

# word machine_time_limit(): returns how many milliseconds the kernel can run for, or 0 for no limit.
.globl machine_time_limit
machine_time_limit:
    mov     $TIME_LIMIT * 1000, %eax
    ret

# int machine_uses_serial_port(): returns 1 if the processor says that it is virtual, or if the kernel is built to use a
# real PC's serial port. Otherwise, it returns 0.
.globl machine_uses_serial_port
machine_uses_serial_port:
    mov     %rbx, %r8
    mov     $1, %eax
    xor     %ecx, %ecx
    cpuid
    mov     %r8, %rbx
    mov     %ecx, %eax
    shr     $31, %eax
    or      $SERIAL_PORT, %eax
    ret

# int machine_multiprocessing(): returns which processors run processes, as `Machine.multiprocessing` says.
.globl machine_multiprocessing
machine_multiprocessing:
    mov     $SMP, %eax
    ret

# int machine_screen_width() and machine_screen_height(): return the size that the kernel is built to ask for, or 0.
.globl machine_screen_width
machine_screen_width:
    mov     $SCREEN_WIDTH, %eax
    ret

.globl machine_screen_height
machine_screen_height:
    mov     $SCREEN_HEIGHT, %eax
    ret

# word processor_id(leaf, register): runs cpuid, and returns eax, ebx, ecx or edx for a register of 0, 1, 2 or 3.
.globl processor_id
processor_id:
    mov     %rbx, %r8
    mov     %edi, %eax
    xor     %ecx, %ecx
    cpuid
    mov     %ebx, %r9d
    mov     %r8, %rbx
    cmp     $1, %esi
    cmove   %r9d, %eax
    cmp     $2, %esi
    cmove   %ecx, %eax
    cmp     $3, %esi
    cmove   %edx, %eax
    ret

# word machine_workspace(): returns the address of 16 KB of zeroed memory, aligned to 16 bytes.
.globl machine_workspace
machine_workspace:
    lea     workspace(%rip), %rax
    ret

# Functions that return addresses, which are declared in the two files called machine.ghul.
.macro address name, symbol
.globl \name
\name:
    lea     \symbol(%rip), %rax
    ret
.endm

address machine_image_start, image_base
address machine_code_start, code_start
address machine_code_end, code_end
address machine_constants_start, constants_start
address machine_constants_end, constants_end
address machine_call_information, call_information
address machine_call_information_end, call_information_end

address machine_call_table, call_table
address machine_throw_null_reference, null_reference_used

# machine_clear(address, length): sets memory to zero.
.globl machine_clear
machine_clear:
    .cfi_startproc
    mov     %rsi, %rcx
    xor     %eax, %eax
    rep stosb
    ret
    .cfi_endproc

.globl port_out
port_out:
    mov     %edi, %edx
    mov     %esi, %eax
    outb    %al, %dx
    ret

.globl port_in
port_in:
    mov     %edi, %edx
    xor     %eax, %eax
    inb     %dx, %al
    ret

.globl port_in_word
port_in_word:
    mov     %edi, %edx
    xor     %eax, %eax
    inw     %dx, %ax
    ret

.globl port_out_long
port_out_long:
    mov     %edi, %edx
    mov     %esi, %eax
    outl    %eax, %dx
    ret

.globl port_out_word
port_out_word:
    mov     %edi, %edx
    mov     %esi, %eax
    outw    %ax, %dx
    ret

# machine_flush(): writes everything that is in the caches to memory.
.globl machine_flush
machine_flush:
    wbinvd
    ret

.globl port_in_long
port_in_long:
    mov     %edi, %edx
    inl     %dx, %eax
    ret

# machine_stop(status): stops the machine. If QEMU has the isa-debug-exit device, it ends with the exit status 2 *
# status + 1. Another device could be at that device's port on a real PC, so this only uses it if the processor says
# that it is virtual. A real PC restarts after RESTART_SECONDS, so that there is time to read the screen.
.globl machine_stop
machine_stop:
    push    %rdi
    call    processors_stop
    pop     %rdi
    mov     $1, %r12d
    jmp     stop

# stop_silently(status): does the same without running any ghūl code, so it doesn't write that the PC restarts.
stop_silently:
    xor     %r12d, %r12d

stop:
    cli
    mov     $1, %eax
    xor     %ecx, %ecx
    cpuid                                   # this changes rbx, but machine_stop doesn't return
    bt      $31, %ecx
    jnc     2f
    mov     $0x501, %edx
    mov     %edi, %eax
    outl    %eax, %dx
1:  cli
    hlt
    jmp     1b

2:  lea     stack_top(%rip), %rsp
    test    %r12d, %r12d
    jz      6f
    mov     $RESTART_SECONDS, %edi
    call    kernel_is_restarting

    # Count the changes of the seconds in the PC's clock. Each wait is for at most 2^34 of the processor's cycles, which
    # is a few seconds, in case the clock doesn't count.
6:  mov     $RESTART_SECONDS, %ebx
3:  call    read_second
    mov     %eax, %esi
    rdtsc
    shl     $32, %rdx
    or      %rax, %rdx
    mov     %rdx, %r8
4:  pause
    call    read_second
    cmp     %eax, %esi
    jne     5f
    rdtsc
    shl     $32, %rdx
    or      %rax, %rdx
    sub     %r8, %rdx
    shr     $34, %rdx
    jz      4b
5:  dec     %ebx
    jnz     3b

    # Write what is in the caches to memory, for the log that `KernelText` keeps. Then restart the processor and the
    # devices, without turning the power off: that would clear the memory.
    wbinvd
    mov     $0xCF9, %edx
    mov     $2, %al
    outb    %al, %dx
    mov     $6, %al
    outb    %al, %dx
    jmp     1b

# read_second(): returns the seconds of the PC's clock in eax.
read_second:
    xor     %eax, %eax
    outb    %al, $0x70
    inb     $0x71, %al
    ret

# machine_panic(text): writes text that ends with a zero byte to the first serial port, and stops the machine. It
# doesn't use the stack or any ghūl code.
.globl machine_panic
machine_panic:
    mov     %rdi, %rsi
1:  lodsb
    test    %al, %al
    jz      3f
    mov     %al, %cl
    mov     $0x3FD, %edx
2:  inb     %dx, %al
    test    $0x20, %al
    jz      2b
    mov     %cl, %al
    mov     $0x3F8, %edx
    outb    %al, %dx
    jmp     1b
3:  mov     $2, %edi
    jmp     stop_silently

.section .rodata
bad_relocation:
    .asciz  "\r\nkernel panic: unexpected relocation type\r\n"

.section .bss
.balign 16
workspace:
    .skip   16384

# The first processor's stack, and the page below it.
.balign 4096
.globl stack_guard
stack_guard:
    .skip   4096
    .skip   STACK_LENGTH
.globl stack_top
stack_top:

# The firmware doesn't load an image unless it has a list of base relocations or is marked as one that can't move. So
# this is a list with one empty block. start applies the real relocations.
.section .reloc, "a"
    .long   0
    .long   10
    .word   0
