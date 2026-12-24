# What the collector would define, for a program without it. See memory.ghul.
.irp name, ghul_alloc, ghul_alloc_atomic, libghul_collector_alloc_root
.globl "$\name"
"$\name":
.endr
    jmp     host_allocate

# There is nothing to start, nothing is finalized, and there are no other threads.
.irp name, libghul_collector_start, ghul_register_finalizer, ghul_foreign_enter, ghul_foreign_leave
.globl "$\name"
"$\name":
.endr
    xor     %eax, %eax
    ret
