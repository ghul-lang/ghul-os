# Functions that a process needs to link if it loads others while it runs, but that this system doesn't have. The
# first cell of a session has everything in the runtime library that its types use, which includes the files,
# connections and processes of Linux.
#
# Calling one of these terminates the process, with a message that names the function. They are weak symbols, so a
# process with library/ uses the real functions that it has instead.

.macro lacks name
.section .rodata
9:  .asciz  "\name isn't part of this system"
.section .text
.weak "\name"
"\name":
    lea     9b(%rip), %rdi
    jmp     "$ghul_stop"
.endm

lacks $ghul_host_directory_create
lacks $ghul_host_file_close
lacks $ghul_host_file_current_directory
lacks $ghul_host_file_kind
lacks $ghul_host_file_last_error
lacks $ghul_host_file_open_read
lacks $ghul_host_file_read
lacks $ghul_host_file_read_into
lacks $ghul_host_flush
lacks $ghul_host_process_add_argument
lacks $ghul_host_process_begin
lacks $ghul_host_process_error
lacks $ghul_host_process_failure
lacks $ghul_host_process_output
lacks $ghul_host_process_run
lacks $ghul_host_random_u32
lacks $ghul_host_signal_watch
lacks $ghul_host_stdin_peek
lacks $ghul_host_stdin_pending
lacks $ghul_host_stdin_read
lacks $ghul_host_stdin_read_line
lacks $ghul_host_stdin_read_to_end
lacks $ghul_host_stdin_wait
lacks $libghul_utf16_make_string
lacks $libghul_utf8_decode
lacks $libghul_utf8_encode
lacks accept4
lacks bind
lacks close
lacks connect
lacks __errno_location
lacks fcntl
lacks free
lacks freeaddrinfo
lacks ftruncate
lacks gai_strerror
lacks getaddrinfo
lacks getpeername
lacks getpid
lacks getsockname
lacks getsockopt
lacks kill
lacks listen
lacks lseek
lacks malloc
lacks open
lacks pipe2
lacks poll
lacks posix_spawnattr_destroy
lacks posix_spawnattr_init
lacks posix_spawnattr_setflags
lacks posix_spawnattr_setpgroup
lacks posix_spawnattr_setsigdefault
lacks posix_spawnattr_setsigmask
lacks posix_spawn_file_actions_addchdir_np
lacks posix_spawn_file_actions_adddup2
lacks posix_spawn_file_actions_addopen
lacks posix_spawn_file_actions_destroy
lacks posix_spawn_file_actions_init
lacks posix_spawnp
lacks pthread_sigmask
lacks read
lacks recv
lacks rename
lacks send
lacks setsockopt
lacks shutdown
lacks sigaddset
lacks sigemptyset
lacks signal
lacks sigtimedwait
lacks socket
lacks statx
lacks strdup
lacks strerror
lacks strlen
lacks syscall
lacks waitpid
lacks writev
