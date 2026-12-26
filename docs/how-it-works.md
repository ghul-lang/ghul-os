# how ghul-os works

The kernel, in `src/`, takes the machine over from the UEFI firmware. It maps memory with its own page tables, takes timer interrupts,
and runs programs. It is ordinary ghūl, with ghūl's garbage collector and an unwinder of its own for exceptions. If something goes
wrong in the kernel, it writes what went wrong and where to the first serial port, and stops.

## programs

Each program has its own memory, heap and collector, and runs without the kernel's privileges. Programs take turns of 10 ms.

If a program does something that it isn't allowed to, or runs for longer than its limit, the kernel stops it, reports why, and carries
on. The first programs are held in the kernel's image. Programs can start others from files.

### starting a program

A program starts another with `Programs.start` (`program/programs.ghul`). `FileSystems.load` reads the executable from a file. The
program that starts it decides:

- its arguments, a list of strings of at most 64 KB in all. The new program reads them from `Program.arguments`
- which services it can call, and which ports it receives calls at
- which devices it is lent
- how much memory and time it can have

The memory and time are taken from the program that starts it until the new one ends, so a program can't get more by starting others.

The kernel tells a program how each one that it started ended. A program can stop those that it started, and the kernel stops any that
are still running when it ends.

### going back

A program can mark its state and later go back to it (`program/marks.ghul`, and `src/marks.ghul` in the kernel). Its own memory and registers
are then as they were at the mark, and `Marks.mark` returns a second time, with the reason. A program goes back when:

- it asks to
- it ends, or the kernel would have stopped it for a fault
- the time that it set has passed
- the program that started it asks for that

A program can also keep its changes, and then it can't go back.

Going back only undoes changes to the program itself. If it wrote a file, the file stays written. The kernel closes handles that the
program was given after the mark, and opens again those that it closed. The program doesn't get the answers to calls that it made after
the mark. If the answer to an earlier call arrived after the mark, the kernel delivers it again. A program can't make a mark while it has a
device, or while a program that it started is running.

The kernel copies a page the first time that the program writes to it after a mark. The copies count towards the program's memory.
`tests/time-marks` measures how long marking and going back take.

### loading into a program

A program can load an executable into its own memory with `Additions.load` (`program/additions.ghul`), and run it. The compiler has to build
the two as cells of one session, which is how ghūl's REPL compiles the lines that you type. The program is the first
cell. `build_additions` in `tools.sh` does that. The code that is loaded uses the program's memory, collector, types and variables, and those
of the code that was loaded before it. An exception can pass from one to the other.

The compiler makes each executable for an address of its own. If there is already something at that address, the kernel refuses to load it, and
the program stays as it was. A program can't unload code, but going back to a mark removes what it loaded after the mark.

The first cell includes more of the runtime library than other programs do, because later cells can use any of it. Some of that library calls
functions that this system doesn't have, such as those for sockets. If a program calls one, it stops (`machine/x86-64/session/session.s`).

## calls

### from a program to the kernel

A program puts a number in `rax` and up to three arguments in `rdi`, `rsi` and `rdx`, and runs the `syscall` instruction. The kernel
returns the result in `rax`. The number is 256 times the version of the calls, which is 2, plus the number of the call. `src/calls.ghul` lists
them.

### from one program to another

A program calls another through a handle that it was given when it was started. The call and its answer are ghūl values. `connection/` and
`format/` turn them into bytes and back, together with descriptions of their types, so programs that were built with different versions of
a type can still call each other. The kernel copies the bytes and doesn't read them. The kernel's part is in `src/messages.ghul`. The
program's part is in `program/messages.ghul`, and gives the answer as a future.

A program can have 32 connections to a service (`Connections.MOST_CONNECTIONS`), unless the service sets another limit, so one program
can't use up the connections that others need. The service counts connections by the handle that they were made through. If a program
passes its own handle on, the two share its 32.

### shared memory

A message can have at most 64 KB, and the kernel copies it. To share more than that, such as a picture, two programs can use the same
memory. One makes a region with `Shared.make` (`program/shared.ghul`) and sends its handle in a message. The other opens it with
`Shared.open`.

- Every program that has the handle can open the region, read and write all of it, and pass the handle on. The kernel doesn't stop two
  programs from writing at the same time, so they have to agree on whose turn it is, for example with a call and its answer.
- The region counts in full towards the memory of every program that has it open. If that is more than a program is allowed, it can't open the
  region.
- The region lasts until every program that opened it has closed it or ended. If the program that made it ends or is stopped, the others
  keep it. A handle by itself doesn't keep the region.
- Going back to a mark doesn't change what is in the region, because other programs use it too. If the program closed the region after
  the mark, the region is open again at the same address. If it opened one after the mark, that one is closed.

## devices

The kernel finds the devices on the PCI bus, but doesn't have drivers for them. A program that starts another can lend it a device. The
new program can then use the device's registers, and a piece of memory that the device can use too, and the kernel tells it when the device
interrupts (`src/devices.ghul`).

While a device or the serial port is lent, the program that lent it can't use it. It gets it back when the other program ends or closes its
handle. So the first program can start the service for each device, and start a service again if it fails (`src/loans.ghul`).

A device can write to any memory, so a program that has one could change any other program or the kernel. Processors have a part that
limits what a device can write to, which the kernel doesn't use yet.

The kernel gets the screen from the firmware, as an area of memory with four bytes for each pixel. It keeps the size that the firmware
chose. A program can be lent the screen in the same way as the serial port, and then draws by writing to that memory (`src/screen.ghul`,
`program/screen.ghul`). Some machines don't have a screen that works like this, and on those the program can't get a handle for
one.

The kernel looks for a PC's keyboard controller, which virtual machines and many laptops have. A program that is lent the keyboard gets the
codes of the keys that are pressed and released (`src/keyboard.ghul`). The mouse is on the same controller, and the kernel
lends it separately (`src/mouse.ghul`). The kernel can't use a USB keyboard or mouse.

## files

The disk is a virtio disk, which QEMU and other virtual machines provide. `services/disk` drives it, and `services/files` keeps files on
it.

A program is given a directory, as a handle to the file service. It can use what is in that directory, and can't use anything above it. It
can pass on a directory inside its own, either to read or to change.

Changes are written to the disk after `save`, or about a second later without it. If the machine loses power, the disk has everything as it
was at one save, and never only part of a save. Every block has a checksum, so if the disk returns wrong data, the program gets an error.
[files/FORMAT.md](../files/FORMAT.md) describes the format.

## starting the system

The kernel starts one program, `services/first` (`src/system/system.ghul`). It gives that program the serial port, the screen, the
keyboard, the mouse, every device that it found, and a view of the executables in the kernel's image. The first program:

1. starts the display, the console, the disk and the files from the image, and lends them their devices. It doesn't start the display if there
   isn't a screen
2. reads the file `start` on the disk. Its first line is the path of a program, then the program's arguments, separated by spaces
3. starts that program with the services `console`, `files` and `display`, and the memory that is left
4. saves the disk and ends when that program ends. The machine then stops

Most tests don't start the system like this. In those, the kernel starts the programs itself, so that it can check what happens to them, and
that it has all its memory back afterwards.

## the display

The display service (`services/display`) has the screen, the keyboard and the mouse. A program that is given the service `display` can show
pictures and read keys:

```ghul
let view = (await Displays.open(Program.service("display"), Displays.Size(500, 300)))!
let picture = view.picture

for x in 0..500 do
    Ghul.Interop.write(picture.address, x * 4, picture.pixel(255, 160, 0))
od

await view.show(Displays.Area(0, 0, 500, 300))
```

The picture is in memory that the program shares with the display. `show` copies the part that you name to the screen. `inputs` waits until
a key or button is pressed or released, or the mouse moves (`services/display/display.ghul`).

One view is in front at a time and gets the keys and the mouse. If it is smaller than the screen, it is in the middle of it. A new view is
in front until the program closes it or ends. The most recently opened of the others is then in front. There can be four views, and the
console's is one of them.

To change which view is in front, press Ctrl-Alt with a function key: F1 for the console, F2 for the view that was opened after it, and so on.

The display draws the mouse's pointer over the views. The pointer appears when you move the mouse, and disappears when you press a key.

The display turns the codes from the keyboard into keys, with the layout of a keyboard from the United States
(`services/display/keyboard.ghul`).

The shell gives the display to the programs in `tools/`, but not to the lines that you type.

## windows

[ghul-gui](https://github.com/ghul-lang/ghul-gui) draws buttons, text fields and other widgets in a window. To use it in a program on the
system, add `windows/windows.ghul` to your sources, define `without_x11` in the manifest, and call `Windows.use_display()` before you open a
window. The program needs the service `display`. `tests/windows` is an example.

Each window is a view of its own, in the middle of the screen. Press Alt-F4 to close it.

## typing at the console

The console service lets you edit the line that you are typing. The left and right arrows, home, end, backspace and delete work as usual, and
so do Ctrl-A, Ctrl-E, Ctrl-K, Ctrl-U and Ctrl-W. The up and down arrows go through the lines that you gave the program before. The console
keeps them in memory, separately for each program, until the program ends. If a program reads a line with `read_line_once`, the console
doesn't keep it.

Ctrl-C drops the line that you are typing. Every program that was reading a line gets the error `Terminals.INTERRUPTED`. A program can also
wait for Ctrl-C with `interrupted`. This is how the shell ends whatever is running.

A program that completes names reads with `edit_line` instead. It can give the line some text to start with, and it gets the line back when
you press Tab as well as when you press Enter. The program can then write the choices, and read the line again with more text already in
it. In other programs, Tab doesn't do anything.

A line that is wider than the terminal can be drawn wrongly while you edit it.

A program can take the keyboard to itself, as an editor does (`take_keys` in `services/console/terminal.ghul`). It then gets every key,
Ctrl-C included, and what you type isn't shown unless the program writes it. The console keeps what other programs write until the
program gives the keyboard back or ends. It also puts the cursor and colors back, and leaves the screen for programs that use all of it. If
the program hasn't read a key for 2 seconds, Ctrl-C takes the keyboard from it. The shell asks for Ctrl-C to always be a key.

`IO.Keyboard` of the runtime library works this way in a program that has `library/keys/` among its sources. The program can also read lines
from standard input, which are those that you type at the console. Press Ctrl-D at the start of a line to end the input. If whoever starts
the program gives it a service with the name `input`, the lines come from there instead (`library/keys/lines.ghul`).

## the console on the screen

If the machine has a screen, the console shows the same text there as on the serial port. It uses the largest of the fonts in `fonts/` that
leaves room for 160 columns, or the smallest if no font does. It keeps the last 1000 lines that left the top of the screen.

Like other terminals, it accepts escape sequences that move the cursor, clear part of the screen, and set colors. It also has a second
screen for programs that use all of it. `GRID` in `services/console/grid.ghul` lists the sequences. It ignores the ones that it doesn't know.

Runs of characters such as `|>`, `->` and `>=` are drawn as one symbol, unless the cursor is in them. A program can write these to change that:

| Sequence | What it does |
| --- | --- |
| `ESC[?9100l` | draws every character by itself |
| `ESC[?9100h` | joins them again |
| `ESC[?9101h` | also draws `=~`, `/\` and `\/` as ≈, ∧ and ∨ |
| `ESC[?9101l` | stops that |

You can type at the keyboard as well as at the serial port. The console turns each key into the bytes that a terminal sends for it
(`services/console/keys.ghul`). Press Shift with page up or page down to scroll half a screen. On a machine without a
screen, you can only type at the serial port.

The console draws at most about 60 times a second, however much a program writes (`services/console/screen_output.ghul`).

### pictures among the text

You can draw an image with [ghul-raster](https://github.com/ghul-lang/ghul-raster) and show it among the text. This works at the shell's
prompt:

```ghul
let image = Raster.IMAGE(200, 100)

image.clear(255ub, 255ub, 255ub)
image.line(10.0, 90.0, 190.0, 10.0)
show(image)
```

The picture scrolls with the text. If it is wider than the screen, the right side is cut off. It can have at most 4 million pixels, which
is also the most that the console keeps for all the pictures together. When there are more, the console drops the oldest. On the serial port you
only see a line with the size of the picture.

To show images from a program of your own, add the sources and the dependency on ghul-raster from `library/pictures/ghul-project.json` to
your manifest, and write `use Pictures.show`. `show` puts the pixels in shared memory, and calls the console with it.

## the shell

You type at the shell (`shell/`) with the editor of ghūl's REPL. The editor takes the keyboard while you type (`shell/typing.ghul`). You can
change any line of what you are typing until you enter it. Enter runs it if it's finished, and starts a new line if a block or a bracket is
still open. After a block of several lines, press Enter on an empty line to run it. Tab completes a name, and Shift-Tab shows what a name
is. In a call of `run`, `run_with_input`, `edit` or `list`, Tab completes a path (`shell/file_names.ghul`). For a program, it shows only
directories and files whose names end with `.ghul`. The up arrow brings back what you typed before, until the shell ends.
[The keys](https://github.com/ghul-lang/ghul-cli/blob/main/docs/repl.md#editing) are the same as in the REPL.

If you type a call of a tool, such as `words("notes.txt", 10)`, the shell starts the program
`tools/words` on the disk. The arguments have to be literal strings or whole numbers. A tool can read every file but can't change any, and it
has 32 MB and a minute.

`edit("notes.txt")` starts a text editor, which is [ghul-edit](https://github.com/ghul-lang/ghul-edit) with the console's screen and keys
(`tools/edit`). It can change files, but can only use the directory of the file that you name. It has 128 MB, and its time isn't limited.

`list("programs", "sort")` shows the names in a directory that have "sort" in them (`tools/list`). Leave out the second argument for all of
its names, and leave out both arguments for the names in the top directory.

`run("hello.ghul")` compiles a program and runs it (`shell/programs.ghul`). The arguments after the file's name go to the program. If you
name a directory instead, the program is made of all the `.ghul` files in it and in the directories below it. A program can read what you
type, and can use the screen. It can change files, but can only use the directory that its source is in. It can have 512 MB, and its time
isn't limited. Press Ctrl-C to stop it, or to stop the compiler. If the program ends with a status other than 0, the shell shows it.

`run_with_input("numbers.txt", "adds.ghul")` does the same, but the program reads its input from the first file.

If a program writes a PNG file and then calls ghul-raster's `show` with its name, you see the picture on the screen, below what the program
has written so far. On the serial port you see its size instead. The program doesn't draw the picture itself: it asks the shell, which starts
the tool `show` to read the file (`tools/show`). You can also call that tool yourself, as in `show("plot.png")`. If the picture is animated,
you see its first frame.

A program can keep temporary files in `/tmp`, which is empty each time that a program starts. That directory is `system/temporary` on the
disk.

A program doesn't share anything with the lines that you type, so what it defines is gone when it ends.

`run` uses the compiler that stays running, so it doesn't wait for the libraries to compile. The result only has the program's own code. The
shell then starts the same program that the lines run in, which has the code of the libraries. That program loads yours and runs it
(`shell/cells/sessions.ghul`).

The compiler has stricter rules for code that is loaded this way. For example, it doesn't allow `await` outside a function, or `pure` classes.
So if it reports anything, or your program ends with a value, the shell compiles the program again with the libraries, and shows what the
compiler reports then. That takes much longer.
The shell doesn't need to do that if one file has mistakes in its syntax, or uses a name that doesn't exist.

Anything else is ghūl. The shell compiles it with the compiler in `system/` on the disk, and shows the type and the value of the last
expression. The compiler stays running (`shell/compiler.ghul`). It compiles the libraries once, marks its state, and goes back to the mark
after each line. Going back takes about 50 ms.

One program runs all the lines (`shell/cells/sessions.ghul`). It loads each line into itself, so later lines can use the functions, types and
variables that a line defined, including open files and functions in variables. The session library of ghūl's REPL works out what each line
uses from the earlier ones (`shell/session_lines.ghul`). `ghul` fetches the library and the editor from the
[ghul-cli repository](https://github.com/ghul-lang/ghul-cli) when you build the shell.

If a line throws an exception, the shell shows the message and the functions that it went through. What the line did before the exception
stays, and later lines can use what it defined.

The program marks its state before each line. The program goes back to the mark if the line causes a fault, uses all of the stack or memory,
calls `exit` or takes longer than a minute, or if you press Ctrl-C. The minute includes the time that the line waits for you to type. The
variables then have the values that they had before the line, and later lines can't use what the line defined. Changes that it made to files
on the disk stay.

If a line declares a type again, earlier functions and variables go on using the type as it was. The shell lists those that do.

The commands that start with `:` and the search for names come from the same library, so they are the same as in ghūl's REPL. The shell
doesn't have `:ref`, `:nuget` and `:replay`. When you press Tab for the first time, or use `:type`, `:hover` or `:complete`, the shell
starts a second compiler (`shell/analyser.ghul`), which takes about 4 seconds. That one stays running too, and returns answers to questions
about text without compiling it to a program. It can have 768 MB. If there isn't enough memory for it, the shell says so and goes on without it.
If `run` needs that memory, the shell stops the second compiler, and starts it again when you next need it.

## exceptions and faults

When an exception isn't caught, the report has the calls that led to it:

```text
kernel stopped: an exception wasn't caught
  Exception(message = no, inner_exception = null)
  thrown at image+0x69ee  Probe.risky
  called from image+0x5e60  Probe.tidy
  called from image+0x2f73  kernel_main
```

`run.sh` adds the names. The kernel finds the calls, and the code that handles an exception, in the tables that the compiler writes for each
function (`common/unwinder.ghul`). It reports faults from the processor in the same way.

## building

`tools.sh` finds the compiler, ghul-llvm, ghul-link and ghul-runtime, and lists the variables that you can set to use other versions of
them. It uses `../ghul-runtime` if that is an unchanged checkout of the release that it names, and `../ghul-link` if you have built it.
Otherwise it downloads the releases that it names to `out/fetched`.

A new program needs a folder with a `ghul-project.json`. In folders that hold many programs, such as `tests/programs/`, the manifest above
them has what they share. `projects.sh` checks that every project compiles, and that every source file is in one. `test.sh` runs it too.

An editor and `projects.sh` can accept a program that a build refuses:

- The root project always includes `format/` and `connection/`, but a build only includes them if you set `RTTI=1`, so that programs that don't
  use them are smaller. If a program uses them and you build it without `RTTI=1`, it doesn't compile.
- Some sources are listed in scripts. `test.sh` lists those of ghul-link, which is in another repository, and builds some of `tests/works/` a
  second time as programs. `compiler/tree.sh` and `shell/system.sh` list what the compiler is given on the system, which doesn't have a `ghul`
  command to read a manifest.

With `COLLECT_EVERY=1` the collector also overwrites the memory that it frees, so a reference that it missed shows up as a wrong answer.
`tests/works/collected` allocates 1 GB, and then takes longer than the time a test is given.
