# The program the kernel can run, held in its image. build.sh names it.
.section .rodata
program_file:
.ifdef WITH_PROGRAM
    .incbin "program.elf"
.endif
program_file_end:

.section .text
.globl machine_program_file
machine_program_file:
    lea     program_file(%rip), %rax
    ret

.globl machine_program_length
machine_program_length:
    lea     program_file_end(%rip), %rax
    lea     program_file(%rip), %rcx
    sub     %rcx, %rax
    ret
