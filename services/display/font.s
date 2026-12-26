# display_font(): returns the address of the length in bytes of the font for the title bars. The font itself is after that.
.section .rodata.font, "a"
.balign 8
font:
    .quad   2f - 1f
1:  .incbin "fonts/fira-code-8x16.font"
2:

.section .text
.globl display_font
display_font:
    lea     font(%rip), %rax
    ret
