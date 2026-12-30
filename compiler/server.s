# The names that the compiler uses for the functions in server.ghul. library.s has versions of these that stop the
# process.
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
same $ghul_host_gc_collect_when_idle, host_collect_when_idle
