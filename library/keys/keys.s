# The names that the runtime library uses for the functions in keys.ghul and lines.ghul. A process without these gets
# the ones in library.s, which stop it.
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
