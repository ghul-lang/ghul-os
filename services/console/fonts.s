# The list of fonts for the screen, with the largest first. Each entry has the address of the font's file, the file's
# length in bytes, and the width of a character in pixels. A 0 ends the list.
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

# console_fonts(): returns the address of the list.
.section .text
.globl console_fonts
console_fonts:
    lea     fonts(%rip), %rax
    ret
