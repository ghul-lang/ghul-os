# What `src/kernel_text.ghul` uses to show the kernel's own text on the screen.

.section .rodata.kernel_font, "a"
.balign 16
font:
    .incbin "fonts/fira-code-8x16.font"
.balign 16
large_font:
    .incbin "fonts/fira-code-16x32.font"

.section .text
# word machine_font(is_large): returns the address of a font, which is a file in the format of fonts/FORMAT.md.
.globl machine_font
machine_font:
    lea     font(%rip), %rax
    lea     large_font(%rip), %rdx
    test    %edi, %edi
    cmovnz  %rdx, %rax
    ret

# word machine_kept_text(): returns the address of 4 KB of memory, for the last text that the kernel wrote.
.globl machine_kept_text
machine_kept_text:
    lea     kept_text(%rip), %rax
    ret

.section .bss
.balign 16
kept_text:
    .skip   4096
