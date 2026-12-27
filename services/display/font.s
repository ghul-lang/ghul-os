# display_font() and display_large_font(): return the address of the length in bytes of a font for the title bars. The font
# itself is after that.
.section .rodata.font, "a"
.balign 8
font:
    .quad   2f - 1f
1:  .incbin "fonts/fira-code-8x16.font"
2:
.balign 8
large_font:
    .quad   2f - 1f
1:  .incbin "fonts/fira-code-16x32.font"
2:

.section .text
.globl display_font
display_font:
    lea     font(%rip), %rax
    ret

.globl display_large_font
display_large_font:
    lea     large_font(%rip), %rax
    ret
