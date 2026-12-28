# Offsets in a processor's own data. gs has the address of that data while the kernel runs. While a process runs, the
# processor keeps the address in another register, and swapgs exchanges the two.

# The storage for the kernel's thread is before CPU_THREAD, which fs points to. The word there is its own address, as
# the convention for thread-local storage requires.
.set CPU_THREAD, 64

# The record that the collector has for each thread: the address of its lists of free cells, its stack pointer when it
# last released the kernel lock, and the end of its stack. Interrupts and system calls start at that stack pointer when
# they arrive while a process runs.
.set CPU_RECORD, 72
.set CPU_CELLS, CPU_RECORD
.set CPU_STACK, CPU_RECORD + 8
.set CPU_STACK_END, CPU_RECORD + 16
.set CPU_NEXT, CPU_RECORD + 24              # the next processor's record, or 0

.set CPU_STACK_GUARD, 104                   # the address of the page below its stack, which isn't mapped
.set CPU_OBJECT, 112                        # its Processors.PROCESSOR
.set CPU_PROCESS_STACK, 120                 # the stack pointer of the process that made a system call
.set CPU_PROCESS_STATE, 128                 # the page for the registers of the process that runs
.set CPU_IS_TO_LEAVE, 136                   # whether that process has to stop running
.set CPU_HAS_LOCK, 137                      # whether this processor has the kernel lock
.set CPU_ID, 140                            # the number that interrupts are sent to it with
.set CPU_TASK, 144                          # the task segment, 104 bytes long
.set CPU_STARTED_AT, 248                    # its count of cycles when it started, or 0 before that
.set CPU_SEGMENTS, 256                      # the segment table
.set CPU_LOCK_WAITED, 320                   # how many cycles it has waited for the kernel lock
.set CPU_LOCK_WAITS, 328                    # how many times it has had to wait for it
.set CPU_SIZE, 336

# What `Processors` allocates for each processor but the first: the page below its stack, its stack, the stack for faults,
# and a page for its data. MEMORY in processors.ghul is the sum.
.set STACK_LENGTH, 262144
.set FAULT_STACK_LENGTH, 16384

# Releases the kernel lock. This only changes the flags. Interrupts must be off, and CPU_STACK must be right.
.macro unlock_kernel
    movb    $0, %gs:CPU_HAS_LOCK
    incl    lock_serving(%rip)
.endm
