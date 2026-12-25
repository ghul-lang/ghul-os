# The names that the compiler has for what server.ghul does. library.s has others that stop the program.
.section .text

.macro same name, as
.globl "\name"
"\name":
    jmp     \as
.endm

same fork, host_fork
same waitpid, host_wait_for_process
same $ghul_host_stdin_read_line, host_read_line
same $ghul_host_stdin_pending, host_has_line
same $ghul_host_stdin_wait, host_wait_for_line
