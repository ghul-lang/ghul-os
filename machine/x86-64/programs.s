# The programs held in the kernel's image. build.sh names them, in programs.inc.
.macro program name, file
    .section .rodata
    8: .ascii "\name"
    9:
    .balign 16
    7: .incbin "\file"
    6:
    .section .data.rel.ro, "aw"
    .quad   8b, 9b - 8b, 7b, 6b - 7b
.endm

.section .data.rel.ro, "aw"
.balign 8
programs:
.include "programs.inc"
.section .data.rel.ro, "aw"
    .quad   0

# machine_programs(): for each, where its name is and its length, and where it is and its length,
# then 0.
.section .text
.globl machine_programs
machine_programs:
    lea     programs(%rip), %rax
    ret
