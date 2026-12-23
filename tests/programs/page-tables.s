.globl change_page_tables
change_page_tables:
    mov     %rax, %cr3
    ret
