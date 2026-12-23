.globl read_storage
read_storage:
    mov     %fs:storage@tpoff, %eax
    ret

.section .tdata, "awT", @progbits
.balign 4
storage:
    .long   7
