.section .text

# page_tables_activate(root): makes the processor use the page tables at root. It also turns on their not-executable
# flag (bit 11 of EFER), and stops the kernel from writing to pages that they don't let it write (bit 16 of CR0).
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

# processor_protect(bits): sets bits of CR4, which turn on features of the processor. The other processors start with the
# first one's CR4.
.globl processor_protect
processor_protect:
    mov     %cr4, %rax
    or      %rdi, %rax
    mov     %rax, %cr4
    ret

# page_tables_forget(address): makes the processor read the entry for an address again.
.globl page_tables_forget
page_tables_forget:
    invlpg  (%rdi)
    ret

# page_tables_join_writes(): an entry can name one of eight kinds of memory. This changes the second from "write
# through" (4), which the kernel doesn't use, to "write combining" (1). The others keep the values that the processor
# starts with.
.globl page_tables_join_writes
page_tables_join_writes:
    mov     $0x277, %ecx
    mov     $0x00070406, %edx
    mov     $0x00070106, %eax
    wbinvd
    wrmsr
    ret
