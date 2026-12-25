.section .text

# page_tables_activate(root): has the processor use the page tables at root, honor
# their not-executable flag (bit 11 of EFER) and stop the kernel itself writing where
# they don't let it (bit 16 of CR0).
.globl page_tables_activate
page_tables_activate:
    mov     $0xC0000080, %ecx
    rdmsr
    or      $0x800, %eax
    wrmsr
    mov     %cr0, %rax
    or      $0x10000, %rax
    mov     %rax, %cr0
    mov     %rdi, %cr3
    ret

.globl page_tables_forget
page_tables_forget:
    invlpg  (%rdi)
    ret

# page_tables_join_writes(): makes the second of the eight kinds of memory that an entry can
# name "write combining" (1), in place of "write through" (4), which nothing uses. The rest stay
# as the processor starts with them.
.globl page_tables_join_writes
page_tables_join_writes:
    mov     $0x277, %ecx
    mov     $0x00070406, %edx
    mov     $0x00070106, %eax
    wbinvd
    wrmsr
    ret
