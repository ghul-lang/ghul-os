# The names that the runtime library has for what files.ghul and memory.ghul do.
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
same malloc, host_take_block
same free, host_give_back_block

# strlen(text)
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

# library_set_error(error)
.globl library_set_error
library_set_error:
    mov     %edi, error(%rip)
    ret

# Milliseconds since 1970 on Linux. Here they are since the machine started, as nothing knows the date yet.
.globl "$ghul_host_wall_clock_milliseconds"
"$ghul_host_wall_clock_milliseconds":
    jmp     host_milliseconds

# A program isn't told what file it was started from.
.globl "$ghul_host_process_path"
"$ghul_host_process_path":
    xor     %eax, %eax
    ret

# There are no signals to hold back while a file is written.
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
