# The names that the runtime library has for what keys.ghul and lines.ghul do. library.s has others that stop the program.
.section .text

.irp name, raw, peek, read, wait, pending
.globl "$ghul_host_stdin_\name"
"$ghul_host_stdin_\name":
    jmp     host_keys_\name
.endr

.irp name, read_line, read_to_end
.globl "$ghul_host_stdin_\name"
"$ghul_host_stdin_\name":
    jmp     host_lines_\name
.endr
