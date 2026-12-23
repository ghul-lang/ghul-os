.globl use_port
use_port:
    mov     $0x3F8, %edx
    outb    %al, %dx
    ret
