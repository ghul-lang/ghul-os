.globl read_table_address
read_table_address:
    sub     $24, %rsp
    sgdt    (%rsp)
    mov     2(%rsp), %rax
    add     $24, %rsp
    ret
