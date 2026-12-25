# The names that the runtime library has for what keys.ghul does. library.s has others that stop the program.
.section .text

.irp name, raw, peek, read, wait, pending
.globl "$ghul_host_stdin_\name"
"$ghul_host_stdin_\name":
    jmp     host_keys_\name
.endr
