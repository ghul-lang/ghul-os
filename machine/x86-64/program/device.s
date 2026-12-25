# Reads and writes the registers of a device. This is in assembly because the compiler could leave out or combine
# reads and writes that it thinks are of ordinary memory.

.section .text

# word device_get(address, size): reads 1, 2 or 4 bytes.
.globl device_get
device_get:
    cmp     $2, %esi
    je      2f
    ja      4f
    movzbl  (%rdi), %eax
    ret
2:  movzwl  (%rdi), %eax
    ret
4:  mov     (%rdi), %eax
    ret

# device_set(address, size, value): writes 1, 2 or 4 bytes. The device can see everything that was written to memory
# before this.
.globl device_set
device_set:
    mfence
    cmp     $2, %esi
    je      2f
    ja      4f
    mov     %dl, (%rdi)
    ret
2:  mov     %dx, (%rdi)
    ret
4:  mov     %edx, (%rdi)
    ret
