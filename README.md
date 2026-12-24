# ghul-os

A small operating system in ghūl, for interest. So far it boots on x86-64 under UEFI, takes the
machine over from the firmware, maps memory with page tables of its own, takes timer interrupts,
and runs ordinary ghūl with ghūl's own garbage collector. It has an unwinder of
its own for exceptions. When something goes wrong it says what and where on the first serial
port, and stops.

It runs programs, each in an address space of its own and without the kernel's privileges. A program
is ordinary ghūl, with its own heap, collector, exceptions and futures. It
writes through the console, which is a program too, and calls other programs with ordinary ghūl
values. If it does something it can't, or runs for longer than it is allowed to, the kernel stops it, says
why, and carries on. Programs take turns of 10 ms. They are held in the
kernel's image, since there is no disk yet.

```sh
./test.sh          # build and boot the kernel once for each test
./build.sh         # build out/esp/EFI/BOOT/BOOTX64.EFI
./run.sh           # boot what was built; KVM=1 uses the processor directly

# a kernel that runs a program, and any assembly for it
RUN=tests/programs/hello.ghul PROGRAM=tests/run-program.ghul ./build.sh

# the console, with programs that use it; type what they ask for, and Ctrl-A x to stop
SERVICES=console RTTI=1 PROGRAM=tests/run-console.ghul \
    RUN="services/console/terminal.ghul $(echo tests/console/*.ghul)" ./build.sh
KEYBOARD=1 ./run.sh

COLLECT_EVERY=1 ./test.sh   # the same tests, collecting at every allocation, which is slow
./probes.sh        # try the features the kernel doesn't have yet
```

It needs a native ghūl compiler, ghul-llvm, ghul-link, a ghul-runtime checkout, GNU binutils, QEMU
and OVMF. `tools.sh` finds the first four, and has the variables that name them.

## layout

- `src/`: the kernel, in ghūl. `machine.ghul` declares what it needs from the machine.
- `program/`: what is linked into a program: how it starts, writes and gets memory.
- `common/`: what both have: exceptions, reports and text.
- `services/console/`: the program that has the serial port. What other programs write goes through it,
  and it reads lines for them. `terminal.ghul` there is for a program that uses it.
- `connection/`: connecting to a service by the types of its operations, and serving them.
- `format/`: the binary format of what programs can send each other: values, and descriptions of
  their types, so that programs built from different versions of a type can still talk. It doesn't need
  the kernel, and `format/test.sh` tests it on Linux.
- `machine/x86-64/`: what the kernel needs, in ghūl and assembly. `program/` there is for a program,
  and `common/` for both: its `runtime.s` stands in for libghul.
- `tests/works/`: features of ghūl that work in the kernel.
- `tests/stops/`: faults, and what the kernel says about each.
- `tests/messages/`: programs that call each other.
- `tests/console/`: programs that use the console, and what is typed at them.
- `tests/several/`: one program that is started several times at once, to do different things.
- `tests/programs/`: programs the kernel runs, most of which do something they can't.
- `probes/`: features that don't work yet.

With `COLLECT_EVERY=1` the collector also overwrites what it frees, so a reference it missed
shows up as a wrong answer. `works/collected` allocates 1 GB, and then takes longer than a
test is given.

There is no C.

## a kernel call

A program puts a number in `rax` and up to three arguments in `rdi`, `rsi` and `rdx`, and executes
`syscall`. The result is in `rax`. The number is the version of the calls, 2, times 256, and which
call it is. `src/calls.ghul` has them all.

## calls between programs

A program can call another through a handle it was given when it was started. The kernel copies the
bytes of the call and of the answer, and knows nothing about what they mean. `src/messages.ghul` is the
kernel's side of it and `program/messages.ghul` a program's, where an answer is a future.

A program can have 32 connections to a service (`Connections.MOST_CONNECTIONS`), or as many as the service
says, so that one program can't use up what the others need. They are counted by the handle they were made
through. Whoever starts a program gives it one of its own, and a program that passes it on shares its 32.

## an uncaught exception

```text
kernel stopped: an exception wasn't caught
  Exception(message = no, inner_exception = null)
  thrown at image+0x69ee  Probe.risky
  called from image+0x5e60  Probe.tidy
  called from image+0x2f73  kernel_main
```

`run.sh` adds the names. The kernel finds the calls, and the code that handles an exception,
from the tables the compiler writes for each function (`src/unwinder.ghul`). A fault the
processor raises is reported in the same way.
