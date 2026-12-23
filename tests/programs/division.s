.globl divide
divide:
    xor     %ecx, %ecx
    mov     $1, %eax
    cltd
    idiv    %ecx
    ret
