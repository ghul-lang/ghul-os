.globl read_storage
read_storage:
    mov     %fs:storage@tpoff, %eax
    ret

.globl read_zeroed
read_zeroed:
    mov     %fs:zeroed@tpoff, %eax
    ret

.globl change_storage
change_storage:
    incl    %fs:storage@tpoff
    addl    $5, %fs:zeroed@tpoff
    ret

# The address at the end of the storage is that place's own.
.globl aligned_storage
aligned_storage:
    mov     %fs:0, %rax
    lea     zeroed@tpoff(%rax), %rax
    ret

.section .tdata, "awT", @progbits
.balign 4
storage:
    .long   7

.section .tbss, "awT", @nobits
.balign 64
zeroed:
    .skip   4
