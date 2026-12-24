# The programs held in the kernel's image, on pages of their own, so that a program can be given a view
# of them that has nothing else in it. common/images.ghul reads this. build.sh names them, in programs.inc.
.macro program name, file
    .subsection 1
    8: .ascii "\name"
    9:
    .balign 16
    7: .incbin "\file"
    6:
    .subsection 0
    .quad   8b - programs, 9b - 8b, 7b - programs, 6b - 7b
.endm

.section .programs, "a"
.balign 4096
programs:
.include "programs.inc"
    .quad   0

# machine_programs(): the address they start at, and machine_programs_end() where the last page ends.
.section .text
.globl machine_programs, machine_programs_end
machine_programs:
    lea     programs(%rip), %rax
    ret
machine_programs_end:
    lea     programs_end(%rip), %rax
    ret
