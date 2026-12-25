# The fonts for the screen, the largest first. For each there is where it is, how long that is and how many
# pixels wide a cell is, and after the last a 0.
.macro font width, height
    .section .rodata.fonts, "a"
    .balign 8
    7: .incbin "fonts/fira-code-\width\()x\height\().font"
    6:
    .section .data.rel.ro.fonts, "aw"
    .quad   7b, 6b - 7b, \width
.endm

.section .data.rel.ro.fonts, "aw"
.balign 8
fonts:
    font    24, 48
    font    16, 32
    font    12, 24
    font    10, 20
    font    8, 16
.section .data.rel.ro.fonts, "aw"
    .quad   0

# console_fonts(): where that starts.
.section .text
.globl console_fonts
console_fonts:
    lea     fonts(%rip), %rax
    ret
