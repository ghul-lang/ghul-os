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
why, and carries on. Programs take turns of 10 ms. The first are held in the
kernel's image, and they can start others from files.

Files are on a virtio disk, which virtual machines have. The disk's driver and the file service are
programs too.

The kernel starts one program, which has every device and starts all the others.

```sh
./test.sh          # build and boot the kernel once for each test
./build.sh         # build out/esp/EFI/BOOT/BOOTX64.EFI
./run.sh           # boot what was built; KVM=1 uses the processor directly

# a kernel that runs a program, and any assembly for it
RUN=tests/programs/hello PROGRAM=tests/kernels/program ./build.sh

# the console, with programs that use it; type what they ask for, and Ctrl-A x to stop
SERVICES=console RTTI=1 PROGRAM=tests/kernels/console \
    RUN=tests/console ./build.sh
KEYBOARD=1 ./run.sh

# a disk of 16 MB for the machine, with a file on it. files/image.sh says what else it can do
files/image.sh disk.img make 4096
files/image.sh disk.img put readme README.md
DISK=disk.img ./run.sh

# the whole system, which starts what the file `start` on the disk names, here a program and its arguments
SERVICES="first console disk files" PROGRAM=src RTTI=1 \
    RUN=tests/system ./build.sh
files/image.sh disk.img put program out/program/program.elf
echo "program one two" > out/start && files/image.sh disk.img put start out/start
DISK=disk.img KEYBOARD=1 ./run.sh

COLLECT_EVERY=1 ./test.sh   # the same tests, collecting at every allocation, which is slow
./probes.sh        # try the features the kernel doesn't have yet
```

It needs the `ghul` command, GNU binutils, QEMU and OVMF, which the dev container has. `tools.sh`
finds the native compiler, ghul-llvm, ghul-link and a ghul-runtime checkout, and has the variables that
name them. It uses `../ghul-runtime` and `../ghul-link` if they are there. Otherwise it fetches the
releases it names into `out/fetched`.

## layout

- `src/`: the kernel, in ghūl. `machine.ghul` declares what it needs from the machine.
- `program/`: what is linked into a program: how it starts, writes and gets memory.
- `library/`: the runtime library's files, such as `IO.File`, over the file service. A program that is built
  with it and is given a service called "files" can use them as it would on Linux.
- `compiler/`: `compiler/test.sh` builds the ghūl compiler as a program for the system. There it compiles a
  program from the disk, which is started. The test takes about 6 minutes and 8 GB. `compiler/server.ghul` is
  what lets it stay running, as `server.elf`, and `compiler/serves.sh` tests that.
- `bigint/`: the arithmetic of whole numbers of any size, which is linked into a program. `bigint/test.sh`
  tests it on Linux, against the C library's.
- `common/`: what both have: exceptions, reports and text.
- `services/first/`: the first program, and the only one that the kernel starts.
- `shell/`: the program that a person types into.
- `services/console/`: the program that has the serial port. What other programs write goes through it,
  and it reads lines for them. `terminal.ghul` there is for a program that uses it.
- `services/disk/`: the program that drives the disk. `disk.ghul` there is for a program that uses it.
- `services/files/`: the program that has the files. `files.ghul` there is for a program that uses it.
- `files/`: the format of files on a disk, which `files/FORMAT.md` describes. It doesn't need the kernel.
  `files/test.sh` tests it on Linux, and `files/image.sh` makes and reads images of disks there.
- `connection/`: connecting to a service by the types of its operations, and serving them.
- `format/`: the binary format of what programs can send each other: values, and descriptions of
  their types, so that programs built from different versions of a type can still talk. It doesn't need
  the kernel, and `format/test.sh` tests it on Linux.
- `machine/x86-64/`: what the kernel needs, in ghūl and assembly. `program/` there is for a program,
  and `common/` for both: its `runtime.s` stands in for libghul.
- `tests/kernels/`: what the kernel does in each test, in place of `src/system/`.
- `tests/works/`: features of ghūl that work in the kernel.
- `tests/stops/`: faults, and what the kernel says about each.
- `tests/messages/`: programs that call each other.
- `tests/console/`: programs that use the console, and what is typed at them.
- `tests/files/`: programs that use files, and the disk.
- `tests/library/`: a program that says the same as it does on Linux.
- `tests/links/`: ghul-link, as a program on the system, links another, which is then started.
- `tests/starts/`: a program that starts others from a file.
- `tests/lends/`: a program that lends the serial port and a disk to those it starts.
- `tests/image/`: a program with a view of the executables in the kernel's image.
- `tests/system/`: what the first program starts from the disk.
- `tests/several/`: one program that is started several times at once, to do different things.
- `tests/programs/`: programs the kernel runs, most of which do something they can't.
- `probes/`: features that don't work yet.

A folder's `ghul-project.json` names the sources of what is built from it. The scripts and editors both
read it, so a new program needs a folder with a manifest. In `tests/programs/` and the other folders that
hold many programs, the manifest above them has what they share. `projects.sh` checks that every project
compiles, and that no source file is left out of the manifest it belongs to. `test.sh` runs it too.

An editor, and `projects.sh`, can still accept what a build refuses:

- The root project always has `format/` and `connection/`, because a library can't contain another one. The
  scripts leave them out unless `RTTI=1` is set, so that a program that doesn't use them is smaller. A program
  that uses them and is built without `RTTI=1` has no errors in an editor, and doesn't compile.
- Some sources are still listed in scripts. `test.sh` lists those of ghul-link, which is in another
  repository. It also builds some of `tests/works/` a second time, as programs, and a folder has
  only one manifest. `compiler/test.sh` lists what the compiler is given on the system, where there is no
  `ghul` command to read a manifest.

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

## devices

The kernel finds what is on the PCI bus, and knows nothing about what any of it does. Whoever starts a
program can give it a device. The program can then use the device's registers, and a piece of memory
that the device can use too, and is told when it interrupts (`src/devices.ghul`).

A program can lend a device, or the serial port, to one that it starts. It can't use it itself until that one has
ended or closed its handle, and then it can again. So a first program can have all the devices, start the service for each,
and start one again that has failed (`src/loans.ghul`).

A device can write to any memory, so a program that has one is trusted with everything. The processor
has a part that can limit a device, which the kernel doesn't use yet.

## files

A program is given a directory, as a handle for the file service, and can reach what is in it and
nothing above it. It can pass on a directory inside that, to be changed or only read.

What a program changes is on the disk after `save`, or by itself about a second later. If the machine
goes off, the disk has everything as it was at one save, never a part of one. Every block has a checksum,
so what the disk gives back wrongly is an error and not a wrong answer.

## starting the system

`src/system/system.ghul` has the kernel start one program, `services/first`, with the serial port, every device that it
found, and a view of the executables in the kernel's image. That program starts the console, the disk and the files from
there, and lends them their devices. Then it reads the file `start` on the disk. The first line is the path of an executable
and its arguments, with spaces between them. The program has the services `console` and `files`, and the memory that is left.
When it ends, the first program saves the disk and ends, and the machine stops.

The view can only be read, and has nothing in it besides the executables (`common/images.ghul`). A program can pass the
handle for it on, and keeps its own, because nobody can change what is there. The first program doesn't pass it on.

Most tests don't start the system like this. They have the kernel start programs itself, so that it can check what happens
to them and that it has all its memory afterwards.

## the shell

`shell/` reads what is typed, a line or several. A call of a tool, such as `words("notes.txt", 10)`, starts the
executable `tools/words` on the disk, and the shell says so if it fails. The arguments have to be literal texts or
whole numbers. A tool can read every file and change none, and has 32 MB and a minute. `exit()` ends the shell.

Anything else is ghūl, which goes to a `Runner` (`runner.ghul`). Nothing else in the shell depends on how that runs
it. `line_programs.ghul` is the one there is: it makes a program of each line, with the compiler in
`system/` on the disk, and starts it. The last expression's value is shown. The compiler stays running
(`compiler.ghul`). It compiles the libraries once, and goes back to how it was then after each line, which takes about 50 ms.

Later lines can use what a line defined (`session.ghul`). Its functions and types go into their programs as source, and
its variables as values, which each program leaves in files in the format that calls between programs use. So a variable
is a copy, and one that can't be sent, such as a function, isn't kept, and the shell says so. A line that fails changes
nothing. Its files are the exception: a line can write to the disk, and that isn't undone.

`shell/system.sh` makes a disk with all this, and `shell/test.sh` tests it. They need the compiler as a program for the
system, so `test.sh` doesn't run them.

## starting a program

A program can start others with `Programs.start` (`program/programs.ghul`), from an executable that
`FileSystems.load` reads from a file. It gives the new one texts, at most 64 KB of them together, which that reads as
`Program.arguments`. It also says which services the new one can call, which ports it receives calls at, what it is lent, and how much
memory and time it can have. A handle is given by name, so a text can say what a handle is for.
The memory and time come out of its own until the new one ends, so starting programs
never gets it more. It is told how each one ends, and can stop it. Those still running when it ends are stopped too.

## going back

A program can mark how it is, and later go back to that (`program/marks.ghul`, and `src/marks.ghul` in the kernel). Its
memory and its registers are then as they were, and `Marks.mark` returns a second time, with the reason. The program goes back
because it asked to, when it ends, in place of being stopped for a fault, after the time that it gave, or because whoever
started it says so. Or it keeps what has changed, and then can't go back.

What it did outside itself isn't undone, such as writing a file. A handle that it was given since is closed, and one
that it closed since is there again. It isn't told the answer to a call that it made since. It can't mark while it waits for an
answer or for a program that it started, or while it has a device.

The kernel copies a page when the program first writes to it after marking. The copies count as the program's memory.
`tests/time-marks` has what all this takes.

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
