# The names that the runtime library and the C library use for the functions in files.ghul and memory.ghul.
.section .text

.irp name, file_kind, file_last_error, file_open_read, file_read_into, file_read, file_close, file_delete, file_rename, file_current_directory, directory_create, directory_delete, directory_entries, directory_entry, directory_set_current
.globl "$ghul_host_\name"
"$ghul_host_\name":
    jmp     host_\name
.endr

.macro same name, as
.globl \name
\name:
    jmp     \as
.endm

same open, host_open
same read, host_read
same write, host_write_file
same lseek, host_seek
same ftruncate, host_set_length
same close, host_close
same rename, host_replace
same malloc, host_take_block
same free, host_give_back_block

# strlen(text): returns the length of text that ends with a zero byte.
.globl strlen
strlen:
    mov     $-1, %rax
1:  inc     %rax
    cmpb    $0, (%rdi, %rax)
    jne     1b
    ret

.globl "$libghul_utf8_encode"
"$libghul_utf8_encode":
    jmp     host_encode

.globl __errno_location
__errno_location:
    lea     error(%rip), %rax
    ret

# library_set_error(error): sets the C library's error number, errno.
.globl library_set_error
library_set_error:
    mov     %edi, error(%rip)
    ret

# On Linux this returns milliseconds since 1970. Here it returns milliseconds since the machine started, because the
# kernel doesn't know the date.
.globl "$ghul_host_wall_clock_milliseconds"
"$ghul_host_wall_clock_milliseconds":
    jmp     host_milliseconds

# The path of the program's own file. A program isn't given this, so it returns 0.
.globl "$ghul_host_process_path"
"$ghul_host_process_path":
    xor     %eax, %eax
    ret

# Files don't have permissions here, so chmod doesn't do anything.
.globl chmod
chmod:
    xor     %eax, %eax
    ret

# This doesn't do anything. What a program writes is shown when it next waits, or when it ends.
.globl "$ghul_host_flush"
"$ghul_host_flush":
    ret

# The first returns 0, because the program doesn't know how much memory it is using. The second doesn't do anything,
# because the collector doesn't run while the program is idle.
.globl "$ghul_host_working_set_bytes"
.globl "$ghul_host_gc_collect_when_idle"
"$ghul_host_working_set_bytes":
    xorps   %xmm0, %xmm0
"$ghul_host_gc_collect_when_idle":
    xor     %eax, %eax
    ret

# These functions don't exist here. Each stops the program, with a message that names the function. They are weak
# symbols, so that a program can define its own.
.irp name, fork, execv, waitpid, strdup, $ghul_host_process_begin, $ghul_host_process_add_argument, $ghul_host_process_run, $ghul_host_process_output, $ghul_host_process_error, $ghul_host_process_failure, $ghul_host_stdin_peek, $ghul_host_stdin_read, $ghul_host_stdin_read_line, $ghul_host_stdin_wait, $ghul_host_stdin_pending
.section .rodata
9:  .asciz  "the program used \name, which there isn't here"
.section .text
.weak "\name"
"\name":
    lea     9b(%rip), %rdi
    jmp     "$ghul_stop"
.endr

# There aren't any signals here, so these don't do anything.
.globl pthread_sigmask
.globl sigtimedwait
pthread_sigmask:
sigtimedwait:
    xor     %eax, %eax
    ret

.section .bss
.balign 4
error:
    .skip   4
