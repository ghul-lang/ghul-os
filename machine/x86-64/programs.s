# The executables in the kernel's image. `common/images.ghul` describes the format. They are on pages of their own, so
# that a process can be allowed to read them without being able to read anything else of the kernel's. `build.sh`
# lists them in `programs.inc`.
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

# machine_programs() returns the address that they start at, and machine_programs_end() returns the end of their last
# page.
.section .text
.globl machine_programs, machine_programs_end
machine_programs:
    lea     programs(%rip), %rax
    ret
machine_programs_end:
    lea     programs_end(%rip), %rax
    ret
