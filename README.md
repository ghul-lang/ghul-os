# ghul-os

A small operating system for x86-64 PCs, written in [ghūl](https://ghul.dev) with a little assembly, for interest.

It starts from UEFI, and runs programs side by side, each in memory that the others can't reach. The disk driver, the file
service, the console and the shell are programs too. You type ghūl at the shell's prompt, and the ghūl compiler, which
also runs on the system, compiles each line:

```text
> 6 * 7
int: 42
> struct POINT(x: int public, y: int public)
> double(n: int) -> int => n * 2
> let points = [POINT(1, 2)] |> LIST(), count mut = double(20)
> points.add(POINT(count, 4)); count = count + 1
> "{points} {count}"
string: [POINT(x = 1, y = 2), POINT(x = 40, y = 4)] 41
> points.clear(); while true do od
^C
the line was interrupted, and what it did was undone
> points.count
int: 2
```

It runs in QEMU, and shows its text on the screen and on a serial port. You type at the keyboard or the
serial port. So far it hasn't been tried on a real PC. Programs can show pictures on the screen. It doesn't have
networking, and it uses one processor.

## what you need

- a Linux computer with an x86-64 processor. Access to `/dev/kvm` makes the system run much faster
- the `ghul` command. To install it, run:

  ```sh
  curl -fsSL https://raw.githubusercontent.com/ghul-lang/ghul-cli/main/install.sh | sh
  ```

- GNU binutils, QEMU and the OVMF firmware. On Debian or Ubuntu, run:

  ```sh
  sudo apt-get install binutils ovmf qemu-system-x86
  ```

In VS Code you can open the repository in its dev container, which has all of these. The first build downloads the ghūl compiler and
the other tools that it needs.

## starting it

To get the source, build a small kernel that writes a line and stops, and start it:

```sh
git clone https://github.com/ghul-lang/ghul-os
cd ghul-os
./build.sh
./run.sh
```

To get to the shell's prompt:

```sh
# make a disk with the shell, the compiler and a file to read
shell/system.sh out/shell.img tests/shell/notes.txt

# build the kernel with the services it starts
SERVICES="first display console disk files" PROGRAM=src RTTI=1 ./build.sh

# start it, with 3 GB of memory
DISK=out/shell.img MEMORY=3072 KEYBOARD=1 KVM=1 ./run.sh
```

The first command takes several minutes, because it builds the ghūl compiler as a program for the system. That needs about 5 GB of
memory. If you don't have access to `/dev/kvm`, leave out `KVM=1`.

To see the system's screen in a window, install `qemu-system-gui` and add `SCREEN=gtk`. You can then type in the window or in the terminal.

Then type some ghūl:

```ghul
IO.File.read_all_text("notes.txt")
```

Press Tab to complete a name. If several names fit, the shell lists them. Lines that start with `:` are commands: `:help` lists them all,
`:type` shows the type of an expression without running it, `:edit` changes an earlier cell and runs it, and `:save` and `:load` keep the
cells in a file.

Type `exit()` or `:quit` to stop the system, or press Ctrl-A and then X to turn the machine off. What you save stays in `out/shell.img`.

## running your own program

A program is ordinary ghūl. This one is `tests/programs/hello`:

```ghul
use default

write_line("hello from a program")
```

To build it into a kernel that runs it and stops:

```sh
RUN=tests/programs/hello PROGRAM=tests/kernels/program ./build.sh
./run.sh
```

You can also put a program on the shell's disk as a tool, and call it from the prompt. The comments at the top of `build.sh`, `run.sh`,
`files/image.sh` and `shell/system.sh` list what each one can do.

## testing

```sh
./test.sh                      # build and start the system once for each test
./test.sh works/list links     # only these tests
COLLECT_EVERY=1 ./test.sh      # collect garbage at every allocation, which is slow
files/test.sh                  # the file format, on Linux. format/, bigint/, fonts/, src/ and services/console/ have one too
compiler/test.sh               # compile a program on the system
shell/test.sh                  # type lines into the shell
```

`test.sh` takes about 15 minutes on 4 processors. The last two build the compiler for the system first, if `out/compiler` doesn't have
it. Set `KVM=1` to make any of them faster.

## finding your way around

[docs/how-it-works.md](docs/how-it-works.md) explains how programs, calls, devices, files and the shell work.

| folder | what is in it |
|---|---|
| `src/` | the kernel |
| `machine/x86-64/` | what depends on the processor: starting up, page tables, interrupts |
| `program/` | what every program is built with: how it starts, gets memory and calls others |
| `common/` | what the kernel and programs share: exceptions, fault reports and text |
| `services/` | the programs that run the display, the console, the disk and the files, and `first`, which starts them |
| `shell/` | the shell |
| `compiler/` | building the ghūl compiler as a program for the system |
| `library/` | `IO.File` and the rest of ghūl's file library, using the file service |
| `connection/`, `format/` | how programs call each other, and the format of what they send |
| `files/` | the format of files on a disk, described in [files/FORMAT.md](files/FORMAT.md), and a tool that makes disks |
| `fonts/` | Fira Code at five sizes for a screen, described in [fonts/FORMAT.md](fonts/FORMAT.md), and the tool that makes them |
| `bigint/` | arithmetic on whole numbers of any size |
| `tests/` | the tests. `test.sh` lists them |
| `probes/` | features of ghūl that don't work in the kernel yet. `probes.sh` tries them |

Each folder with something to build has a `ghul-project.json` that lists its sources. The scripts and ghūl's editor support both read it.

## license

[MIT](LICENSE), except for the `.font` files in `fonts/`, which are made from Fira Code and are under the
[SIL Open Font License](fonts/OFL.txt).
