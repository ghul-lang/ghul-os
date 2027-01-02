# ghul-os

ghul-os is a small operating system for x86-64 PCs, written in [ghūl](https://ghul.dev) with a little assembly.

![The desktop at 3840 by 2160: an editor with ghūl source, windows with pendulums, a clock and a system monitor, the shell's prompt behind them, and a dock at the bottom](docs/desktop.png)

**This is an experimental operating system, provided without warranty of any kind (see [the license](LICENSE)). If you run it on your own
hardware, you do so entirely at your own risk: it could destroy your files, or damage the computer permanently so that it no longer starts
(brick it). If you aren't sure, don't run it on a real computer; run it in a virtual machine instead.**

It boots from UEFI firmware. It has a microkernel with preemptive multitasking, and each process has its own address space. The disk
driver, the file system, the display, the console and the shell are processes in user mode. At the shell's prompt, you type ghūl. The ghūl compiler also
runs on the system, and compiles each line that you enter:

```text
1> 6 * 7
int: 42
2> struct POINT(x: int public, y: int public)
3> double(n: int) -> int => n * 2
4> let points = [POINT(1, 2)] |> LIST(), count mut = double(20)
5> points.add(POINT(count, 4)); count = count + 1
6> "{points} {count}"
string: [POINT(x = 1, y = 2), POINT(x = 40, y = 4)] 41
7> points.clear(); while true do od
^C
the line was interrupted, and what it did was undone
8> points.count
int: 2
```

You run it in QEMU, a virtual machine. It shows its text on the screen and on a serial port, and you can type at the keyboard or at
the serial port. Programs can also show pictures on the screen.

The system has also run on one real PC. It runs processes on all the processors, but support for multiprocessing (SMP) is new, so in
QEMU the machine only has one processor unless you [set `PROCESSORS`](#running-a-release). In QEMU, you can also
[send requests](#sending-requests-to-an-http-service) from the prompt to HTTP services through a UDP proxy. The system doesn't have TCP yet.

## running a release

Each [release](https://github.com/ghul-lang/ghul-os/releases) has the kernel and a disk image, so you can run the system without building it.
You need a Linux computer with an x86-64 processor, QEMU and the OVMF firmware. On Debian or Ubuntu, run:

```sh
sudo apt-get install ovmf qemu-system-gui qemu-system-x86
curl -fLO https://github.com/ghul-lang/ghul-os/releases/latest/download/ghul-os-x86-64.tar.xz
tar -xf ghul-os-x86-64.tar.xz
ghul-os/start.sh
```

The download is about 15 MB, and the files take about 185 MB. The disk also has about 1,700 [Rosetta Code programs](#rosetta-code-programs).
[At the prompt](#at-the-prompt) has things to try.

The system's screen is in a window, and you can type there or in the terminal. If you don't want a window, set `SCREEN=none` and leave out
`qemu-system-gui`. The system then doesn't have a screen, so it can't show pictures.

The virtual machine has half as much memory as your computer, but at least 3 GB and at most 6 GB. You can choose the amount with `MEMORY`,
which is a number of megabytes. If you set it to less than 1792, there might not be enough memory for the text editor to check your ghūl source
while other programs are running. If you also open a second shell, use at least 1920.

It has one processor. You can change that with `PROCESSORS`, as in `PROCESSORS=4 ghul-os/start.sh`. Several programs can then run at the same time.
Don't give it more than your computer has.

## building it

You need:

- a Linux computer with an x86-64 processor. Access to `/dev/kvm` makes the system run much faster
- the `ghul` command. To install it, run:

  ```sh
  curl -fsSL https://raw.githubusercontent.com/ghul-lang/ghul-cli/main/install.sh | sh
  ```

  You need version 13.14 or later. If you have an older one, run `ghul update`

- GNU binutils, QEMU and the OVMF firmware. On Debian or Ubuntu, run:

  ```sh
  sudo apt-get install binutils ovmf qemu-system-x86
  ```

In VS Code you can open the repository in its dev container, which has all of these. The first build downloads the ghūl compiler and
the other tools that it needs.

## starting it

To get the source, build a small kernel that writes a line and halts, and boot it:

```sh
git clone https://github.com/ghul-lang/ghul-os
cd ghul-os
./build.sh
./run.sh
```

To get to the shell's prompt:

```sh
# make a disk image with the shell, the compiler and a file to read
shell/system.sh out/shell.img tests/shell/notes.txt

# build the kernel with the services it starts
SERVICES="first display console disk files usb" PROGRAM=src RTTI=1 ./build.sh

# boot it, with 3 GB of memory
DISK=out/shell.img MEMORY=3072 KEYBOARD=1 KVM=1 ./run.sh
```

The first command takes several minutes, because it builds the ghūl compiler as a program for the system. That needs about 5 GB of
memory. If you don't have access to `/dev/kvm`, leave out `KVM=1`.

If the machine doesn't have a virtio disk, add `DISK=out/shell.img` to the `build.sh` command. The disk image is then part of the kernel, and
what you save is lost when the machine stops. With `PC=1` and `SCREEN=gtk`, `run.sh` starts a machine without a serial port or the disk, as many
PCs are.

A real PC restarts a minute after the kernel stops. Set `RESTART_SECONDS` for `build.sh` to change that. Set `TIME_LIMIT` to stop the
kernel after that many seconds. If the PC has more than 8 GB of memory, the kernel also keeps a log there, of its own text and what programs
print. To read it, see [reading the system log](#reading-the-system-log). You can also read it from Linux after the restart, as `kept-log.sh`
explains.

On a real PC that has a screen, the system doesn't use the serial port. If you connect to that port from another computer, set `SERIAL_PORT=1`
for `build.sh`.

To run processes on all of the machine's processors, set `SMP=all` for `build.sh`. This is the default for the scripts in `release/`. With
`SMP=cores`, the kernel uses one hardware thread of each core. In QEMU, you also need `PROCESSORS=4,cores=2,threads=2` for `run.sh`.

With `usb` in `SERVICES`, you can use a USB keyboard and mouse. In QEMU, you also need `USB="usb-kbd usb-mouse"` for `run.sh`.

To start a real PC from a USB stick, `release/pack.sh` and `release/pc.sh` make an archive with the kernel and a README that says how.

On a PC with Intel HD Graphics 6000, the kernel can use more pixels than the firmware does. If the monitor lists 3840 by 2160 pixels at 30 Hz, the
kernel uses that size, or else 1920 by 1080 at 60 Hz. If you then don't see a picture, restart the PC and press Escape when the kernel asks, within 3
seconds. The screen then keeps the firmware's size until the next restart. On other machines, the kernel always uses a size that the firmware has.
On a PC with that graphics hardware, the kernel uses page flipping, with two framebuffers in memory. At 3840 by 2160 pixels, they take about 64 MB.

If the screen is at least 2560 pixels wide, a program's window is twice as large. The programs in `examples` then draw with every pixel of the
screen, because they open their windows with `WindowFeature.SHARP`. If a program doesn't do that, the system shows each of its pixels as four.

To see the system's screen in a window, install `qemu-system-gui` and add `SCREEN=gtk`. You can then type in the window or in the terminal.
While your pointer is over the window, the system's pointer follows it. If your desktop uses Wayland, press Ctrl-Alt-G to use keys such as Alt-F4 in
the system, and press it again to use them on your desktop.
To view the screen from another computer, add `SCREEN=spice` instead.
[The release's README](release/README.md#viewing-the-screen-from-another-computer) says how to connect.

### at the prompt

Type some ghūl:

```ghul
IO.File.read_all_text("notes.txt")
```

You can also draw a picture, and show it below the prompt:

```ghul
let image = Raster.IMAGE(200, 100); image.clear(255ub, 255ub, 255ub); image.line(10.0, 90.0, 190.0, 10.0)
show(image)
```

Press Tab to complete a name. If several names fit, the shell lists them. In a string, Tab completes the path of a file or
directory. After the `(` of a call, it shows the parameters. Lines that start with `:` are commands: `:help` lists them all,
`:type` shows the type of an expression without running it, `:change` changes an earlier cell and runs it, `:save` writes the cells
to a file, and `:load` runs the cells in a file.

To call a function without parentheses and quotes, type `:` before its name. `:cd examples` is the same as `cd("examples")`, and `:run hello.ghul`
is the same as `run("hello.ghul")`. Put an argument with a space in quotes, as in `:edit "my notes.txt"`. This works for every function whose
parameters are text, numbers or `bool`, including those that you define.

`edit("notes.txt")` opens a file in [the text editor](#editing-a-file), `run("hello.ghul")` compiles a program and runs it, `ls()` lists
the files, and `cat("notes.txt")` shows one.

Paths start from the current directory, which is the top one at first. `cd("examples")` changes it, and `cd()` goes back to the top. The prompt
shows where you are.

To make the console's text larger or smaller, press Ctrl-+ or Ctrl--. Ctrl-0 sets it back to its usual size. To scroll back, use the mouse
wheel, or press Shift-Page Up.

`run` compiles quickly because it doesn't optimize your program's code. A program that calculates for a long time often takes about twice as
long as it does if you build it with `ghul build`.

### running a project's tests

`test("examples/timer")` compiles the tests of a project and runs them. It shows each test that fails, and then how many passed. To run only some of the tests, add a pattern
for their names:

```ghul
test("examples/timer", "*pause*")
```

A test is a function with the attribute `@test()`. The project's `ghul-project.json` lists the files with tests in
[its section `test`](https://github.com/ghul-lang/ghul-cli/blob/main/docs/projects.md#testing), as it does for `ghul test` on Linux. If the project
doesn't have that section, the shell uses `tests/ghul-project.json` in the project's directory. The tests can use the files in the project's directory, with paths that start from there.
If they take longer than 60 seconds, the shell terminates them.

### editing a file

`edit` opens a file in a window, and you can still type at the prompt. The editor saves the file when you stop typing for a second,
and when you close it. To close the editor, press Ctrl-Q or close its window. If the file doesn't exist, the editor creates it.

To undo a change, press Ctrl-Z. You can also undo changes that are already saved, until you close the file. If another program has changed the file
since you started typing, the editor doesn't save it until you press Ctrl-S.

There is one editor for each project. If you call `edit` with another file of the same project, the file opens in the window that you already
have. To switch between files, press Ctrl-O, or start with the list of files by naming a directory, as in `edit("examples/clock")`. The
project is the nearest directory above the file with a `ghul-project.json`. If you don't have one, it's the directory of the file.

To copy text to another program, select it in the editor and press Ctrl-C. Ctrl-V pastes it in another window that you can type in, or at the prompt. If
you paste several lines at the prompt, they don't run until you press Enter.

In the editor, a click moves the cursor, and you can drag to select text. Ctrl-click a name to go to its declaration. The mouse wheel
scrolls the text, or the program's output if the pointer is over that.

If the file's name ends with `.ghul`, the editor shows the source in color, and the ghūl compiler checks it while you edit. The editor
underlines errors and warnings, and shows the message for the line that the cursor is in at the bottom. If you rest the pointer on a name
for half a second, the editor shows its declaration and documentation. These keys help you write ghūl:

| key | effect |
|---|---|
| Ctrl-Space | list the names that you can write at the cursor. The list also opens when you type a `.` |
| Enter or Tab | choose a name from that list |
| Ctrl-E or F1 | show the declaration and documentation of the name at the cursor, or the whole message of an error |
| Ctrl-P or F8 | go to the next error or warning |
| Ctrl-D or F12 | go to the declaration of the name at the cursor, also if it's in another file or a library. You can't change a library's file |
| Ctrl-B or Alt-Left | go back to where you were before that. Alt-Right goes forward again |
| Ctrl-U or Shift-F12 | list the uses of the name at the cursor |
| Ctrl-O | list the files of the project, and open the one that you choose |
| Ctrl-W | close the file. If it's the only one, the editor quits |
| F5 | save, compile and run the program |
| F6 | type the program's input |
| Ctrl-T | ask [the coding agent](#the-coding-agent) for something |
| Ctrl-K | list the editor's actions, each with a letter that chooses it |

[The editor's README](https://github.com/ghul-lang/ghul-edit#keys) lists the other keys.

F5 shows the program's output in a panel under the text. Escape stops the program or closes the panel. If the project has a file
`run.in`, the program reads it as its input, and if it has `run.expected`, the editor compares the output with it. A program that reads
single keys runs in its own window instead.

The first check takes a few seconds. If the editor shows `there isn't enough memory to check this file`, close some programs, or start the system
with more memory, as in `MEMORY=4096`. You can still edit the file, and the editor checks it when there is enough memory.

The compiler checks a file together with the other `.ghul` files in its directory and the directories below. If a program has files in several
directories, put a `ghul-project.json` in the top one, so that they are all checked together. The file can be empty. To choose the files
yourself, list them in `sources`, for instance to leave out a draft that doesn't compile:

```json
{
    "sources": ["*.ghul", "shapes/**/*.ghul"]
}
```

`*` stands for any characters in a name, and `**` for any directories. `run` uses the same files if you give it the directory. The errors are
up to date while you type, also for the other files that you have open.

If a program uses `ghul-raster` or `ghul-gui`, list it in `dependencies`. If you don't, `run` can't compile the program, and
`ghul build` on another computer can't either.

How many programs can be checked at the same time depends on the memory. If the editor shows `other projects are using the memory`, stop typing in
the others for a moment.

### programs with windows

The folder `examples` on the disk has a few small programs that open a window:

```ghul
run("examples/clock")
run("examples/pendulums")
run("examples/order")
run("examples/monitor")
run("examples/logo")
run("examples/calculator")
run("examples/calendar")
run("examples/timer")
run("examples/blocks")
run("examples/reader", "examples/clock/face.ghul")
run("examples/notes")
run("examples/sensors")
```

- `calculator` is a pocket calculator with a memory.
- `calendar` is a desk calendar. `calendar("2027-03-28")` opens it at that day.
- `timer` is a kitchen timer and a stopwatch. `timer(3.5)` starts it with three and a half minutes. To move it, drag the panel below the dial.
- `blocks` is a game of falling blocks. `blocks(true)` starts a game that plays by itself. It moves slowly at the first level, and faster at each level after that. To play it yourself, press a key that moves a piece.
- `reader` shows a text or Markdown file. You can also call it by name, as in `reader("examples/clock/face.ghul")`.
- `notes` puts sticky notes on the screen, in front of the console. Click a color in the window `notes` to add one, and drag a note by its top edge
  to move it. If you close that window, the notes go away until you run `notes` again. The program saves them in
  `examples/notes/saved/notes.txt`. On a PC that you start from a USB stick, the system keeps only the files in `/saved`, so your notes are gone after a
  restart.
- `sensors` shows the temperature, speed, power and voltage of the processor over the last minute. You need a real PC with an Intel processor,
  because a virtual machine doesn't have these sensors. The system only reads the power and the voltage on processors of the same model as the
  Core i5-5250U. The speed of a
  processor is its average while it is awake, so an idle processor has one too.

The monitor shows how busy each processor is, the total for all of them, and how much memory is in use. To see the processes too, open it with
`monitor()`, as described in [listing the processes](#listing-the-processes).

The clock is round, and doesn't have a title bar. Drag it to move it, and turn the mouse wheel on it to change its size. To close it, click it, and
then click the x that appears below the middle. The timer has an x too, and you can change its size with the keys + and -.

You can leave out `examples/`, as in `run("clock")`. If a program isn't in the current directory, the shell looks in `saved` and then in
`examples`. Type `search_path()` to list those directories, or `search_path(["saved", "examples", "programs"])` to replace them.

You can also call these programs by name. `clock` has a second function, which shows a time that you give it:

```ghul
clock()
clock("10:08:36")
```

These are ordinary ghūl functions, so you can pass any expressions as the arguments, and call them in a loop:

```ghul
for hour in 1::3 do clock("0{hour}:00:00") od
```

If the shell waits for the program to end, the function returns a value with the program's exit status, as in `run("hello.ghul").status`. A
function for a program with a window doesn't wait. You can pass the value that it returns to `stop`:

```ghul
let face = clock()
stop(face)
```

The shell's own functions, such as `run`, `start` and `ls`, work in the same way:

```ghul
for time in ["10:08:36", "12:00:00"] do start("examples/clock", time) od
ls("examples") |> filter(f => f.is_directory) |> count()
```

To list the functions for programs, type `programs()`. Press Tab to complete their names, and F1 to see their parameters.

To call a program of your own like this, describe its functions in the `shell` section of its `ghul-project.json`, as in
`examples/clock/ghul-project.json`. [The documentation of ghul-cli](https://github.com/ghul-lang/ghul-cli/blob/main/docs/projects.md) explains
that section. Put the program's folder in a directory of the search path, and type `programs()` so that the shell reads the file.

If your program reads a file, give its function a parameter of type `file`. When you call `words("notes.txt")`, the program can read the
directory that `notes.txt` is in, but not its own directory. To let it change the files there too, add `"access": "write"` to the parameter.

You can drag a window by its title bar. You can also resize these windows, by dragging the right or the bottom border, or the corner between
them. To maximize one, click the square button in the title bar or press Alt-F10. Do the same
again to restore it. To put one in a half of the screen, drag it to the left or the right edge, or press Ctrl-Alt with an arrow key. For a quarter, drag
it to a corner or press a second arrow key. To choose from a grid instead, hold the square button. To minimize a window, click the button with the line or press Alt-F9. To close a window, click the button at the right of the title bar or press Alt-F4. To see how one works, open its source in the
editor, as in `edit("examples/clock/face.ghul")`. You can change it and run it again.

`run` waits until the program ends. To keep a program open while you do something else, use `start` instead:

```ghul
start("examples/clock")
start("examples/pendulums")
```

When a program opens a window, that window gets what you type. To type at the prompt again, click the console or press Ctrl-Alt-F1.

The dock at the bottom of the screen lists the console and the windows, with a small picture of each. If there isn't room for all the names, some entries or all of them only have the picture. Click a name to go to that window, or to restore it if you minimized it. If you
can already type in the window, a click on its name minimizes it.

To minimize all windows, click `console` in the dock or press Ctrl-Alt-D. Do that again to bring the same windows back.

If a program that you start writes text or reads a line, it gets a terminal window for that. Press Ctrl-C in that window to stop the program.
You can resize the window and change the size of its text, with the same keys as in the console. When the program ends, press a key to close the
window.

The pictures that a program shows are in its terminal window too. If a picture is too large for the window, the window grows, unless you have
resized it yourself.

`started()` lists the programs that are running, with their numbers, and `stop(1)` ends program 1. Each of them can use as much memory as there is. To
set a limit, use `start_with_memory(200, "examples/clock")`, with the number of megabytes.

The screen can have 15 windows, and all the notes together count as one. If you try to open another one, the shell shows a message, and you have to close a window or stop a program first. A
program with a window of its own can need a second one for the text that it writes.

You can also run them on Linux, if you have an X11 display. Run `ghul run` in the program's folder, such as `examples/clock`.

### opening another shell

`shell()` opens a second shell in a window, so you can run a line in one while the other is busy:

```ghul
shell()
```

Each shell has its own variables, history and line numbers, starting from 1. A new shell starts in the current directory and with the search path
of the one that you opened it from. If you change those in one shell, the other keeps its own. Ctrl-C stops only what is running in that window.

`started()` shows the same list in every shell, including the other shells. You can stop a program from any of them.

To close a shell, type `exit()` in it or close its window. That stops the line or the program that it is running. Programs that you started
with `start`, and editors, stay open. `exit()` in the shell on the console closes the others and shuts the system down.

Another shell uses about 50 MB of memory at first. Your lines can make it use more, so `shell()` only opens one if there is room for 128 MB, or more on a
large screen.

### listing the processes

`processes()` lists the processes that are running, with the busiest first. For each one, it shows:

- its number, and its name or the path of its program
- whether it is a service, which is a part of the system, or a program
- its CPU use, as a percentage of the time of all the processors, measured over half a second
- how long it has run since it started, and how much memory it has
- its state: running, ready to run, or waiting

The last rows are for the kernel, the memory that processes share, what is free, and the total.

You can also use the list in an expression. These lines show the programs that have more than 100 MB of memory:

```ghul
for p in processes() do
    if !p.is_service /\ p.memory > 100_000_000L then
        write_line(p.name)
    fi
od
```

The other fields are `number`, `state`, `cpu`, which is a percentage, and `seconds`, which is the CPU time.

`monitor()` opens the monitor in a window. Press Tab or click Processes to change from the graphs to the same list, which is updated every second.
If the list doesn't fit, scroll it with the mouse wheel or the arrow keys, or make the window larger. The monitor that you open with
`start("monitor")` can only show the graphs.

### reading the system log

`system_log()` shows the last 100 lines of the log since the system started. The log has the kernel's text and what was written to the console,
but not text in windows. `previous_system_log()` shows the log of the previous start, for example to find out why the system stopped.

In an expression, the log is a list of all its lines:

```ghul
for line in previous_system_log()! |> filter(l => l.contains("error")) do
    write_line(line)
od
```

The system only keeps a log on a computer with more than 8 GB of memory. On other computers, both functions print that there isn't a log, and return
`null`. To see the text there as the system writes it, use the console. The log is in memory, and holds the last 1 MB of text. You can read the
previous log after a restart, but not after the computer was turned off.

Programs can't read the log, because it can have text that other programs wrote.

### exploring the files

`explore()` opens a window with a list of the files in the current directory. `explore("examples")` starts in another directory. Double-click a
directory to open it, or `../` to go up. Double-click a text file to open it in the editor.

To compile and run a program, select its directory or its source file, and click Run. The program starts as it does with `start`. If there are
errors, they appear above the prompt. To open the selected file in the editor, click Edit. If you select a directory, the editor lists its files.

You can scroll the list with the mouse wheel or the arrow keys, and resize the window to see more of it. The list doesn't update by itself. To see new files, click Refresh.

### sending requests to an HTTP service

You can send a request from the prompt to an HTTP service, such as a language model (LLM), and the proxy streams the reply back. A small program
on your Linux computer, [the proxy](proxy/README.md), passes the request on to the service.

In QEMU:

1. Build the proxy with `proxy/build.sh`, and start it with `out/proxy/ghul-os-proxy`.
2. Add `network` to `SERVICES` when you build the kernel.
3. Set `NETWORK=user` for `run.sh`.

The proxy has a service for trying it out, `echo`, which slowly sends back what you send:

```ghul
Proxies.ask("echo", "the proxy sends this back in parts")
```

To do the same from a real PC, put a file with the network's settings on the USB stick. [The PC build's README](release/README-pc.md#sending-requests-to-an-http-service) describes the file.

To use other services, write [a settings file](proxy/README.md#settings) for the proxy. The prompt, the text editor and the coding agent can use the proxy. A program that you start
with `run` or `start` can't.

### the coding agent

`agent("examples/clock")` opens a coding agent in a window. It is [ghul-agent](https://github.com/ghul-lang/ghul-agent) with an LLM that runs on another
computer. It can read and change the files in that directory, look up names, check the source with the compiler, run the program and its tests, and run a few lines of code that
use the program's functions.

1. Start a model on your Linux computer, with a server that has the Anthropic Messages API, such as llama.cpp's `llama-server`. The agent has only been
   tried with Gemma 4 12B. To use a service that needs an API key instead, see [the settings for a Claude model](proxy/README.md#the-coding-agents-model).
2. Add the model to [the proxy's settings file](proxy/README.md#settings), with the name `gemma`:

   ```
   service gemma http://127.0.0.1:8080/v1/messages
     header anthropic-version: 2023-06-01
     accepts-images yes
   ```

   If your model doesn't accept images, leave out the last line.
3. Start the proxy with that file, and start the system as in [the section above](#sending-requests-to-an-http-service).

If the proxy has several services for models, you can name one, as in `agent("examples/clock", "gemma")`.

The directory in the call is the agent's workspace, which is the only one that it can change. If it needs other projects as examples, list their directories too:

```ghul
agent("dev-box/viewer", ["dev-box"])
agent("dev-box/viewer", ["dev-box", "programs"], "gemma")
```

The agent can only read those. For a new project, make its directory first, with `IO.Directory.create_directory("dev-box/viewer")`.

Type what you want it to do. The agent changes files without asking you first, and shows each change. `/undo` puts back the changes of the last turn, Ctrl-C stops a reply
or a program that the agent runs, and `/quit` closes the window.

- The agent can only use files in its workspace and in the directories that you list. It can also read the example programs and the source of the libraries for
  windows and images. For the agent, those are in `/reference`. It sends what it reads to the model, so it shows these directories when it starts.
- In what you type to the agent, a path that starts with `/` is the same as in the shell. Other paths start from the workspace.
- A program that the agent runs can only read the files in the workspace, with paths that start from there, and can write in `/tmp`. It can't use the network. It can use 64 MB of memory, and
  the shell terminates it after 10 seconds. The same is true for the project's tests, but they can take 60 seconds.
- Code that the agent runs to try a function has the same limits, and each time it starts afresh. If its last line is a picture, such as a `Raster.IMAGE`, and the model accepts
  images, the agent sends the picture to the model. In this way it can check what a drawing function draws.
- That code can also run your program, and change files in the workspace. It works on a copy, and the agent makes the changes in your files only if the code ends without
  an error. You see each change, and `/undo` puts the files back.
- If the program's `ghul-project.json` has `"opens": "window"` in its section `shell`, the program can open one window, and the time limit ends when the window opens. You can
  keep typing to the agent, because the window doesn't get the keyboard focus until you click it. The agent can't see that window, so tell it what is wrong. The program
  runs until you close its window, the agent runs it again, or the agent ends.
- If the model accepts images, the agent can also click and type in a program's window itself, and get pictures of it. You don't see that window, because it isn't on the screen.
- If you have just typed in a file and the editor hasn't saved it yet, the agent can't change that file. When the agent changes a file, the editor loads it again.

You can also ask the agent from the text editor. Press Ctrl-T, type what you want and press Enter. The editor saves the project's files, and the project's
agent comes to the front with your request. If the project doesn't have an open agent, this opens one. The agent gets the name of the file and the line that the cursor is in, with the text that you
selected and the compiler's message for that line. If the agent is busy, it starts on your request after the turn that it is working on. In the editor, Ctrl-Z
undoes a change that the agent made to a file that you have open.

### using files on your Linux computer

[The file server](file-server/README.md) lets ghul-os use one directory on your Linux computer, as `/dev-box`. You can edit, compile and run the
programs in it without copying them to the disk:

```ghul
run("/dev-box/hello.ghul")
```

### using programs on your Linux computer

ghul-os can show [a program that runs on your Linux computer](remote/README.md), such as a web browser, in a window of its own:

```ghul
remote("browser")
```

It needs a server on the Linux computer, which isn't in this repository yet.

### recording the screen

ghul-os can [record its screen](screen-stream/README.md) and send the recording to your Linux computer over the network. This also works on a real PC.

### Rosetta Code programs

You can put about 1,700 of [ghūl's Rosetta Code solutions](https://github.com/ghul-lang/ghul-rosetta-code) on the disk. Run these commands
in place of the first one above:

```sh
shell/rosetta.sh out/rosetta
shell/system.sh out/shell.img tests/shell/notes.txt out/rosetta
```

Then list the ones about sorting, open one in the editor, and run it:

```ghul
ls("rosetta", "sort")
edit("rosetta/sort-stability/sort-stability.ghul")
run("rosetta/sort-stability")
```

The file `run.expected` beside each program has the output to expect. If there is also a `run.in`, the program needs input. That file is an
example of input. You can type your own, or use the file: `run_with_input("rosetta/abc-correlation/run.in", "rosetta/abc-correlation")`.

`shell/rosetta-without` lists the solutions that don't work on the system yet, and what they need.

### finding the version

`version()` shows the version of the system. The system also shows it when it starts, in the line that begins with `starting: ghūl OS`.

### shutting down

Type `exit()` or `:quit` to shut the system down, or press Ctrl-A and then X to stop the virtual machine. What you save stays in `out/shell.img`.

### when a service fails

If one of the system's own services fails, such as the display or the file system, the system restarts all its services and the shell. The console
shows which service it was. You lose what wasn't in a file: all programs close, text in an editor that you haven't saved is gone, and
so are the shell's variables and history. Saved files stay. If something fails three times in a minute, the system stops and shows the reason on
the screen. A PC restarts a minute later.

### keeping your files on a second disk

When you make a new `out/shell.img`, you lose the files that you saved in the old one. To keep them, make a second disk, here with 64 MB:

```sh
files/image.sh out/saved.img make 16384
```

Then add `DISK2=out/saved.img` to the `run.sh` command. The system shows the files on that disk in the folder `saved`:

```ghul
IO.File.write_all_text("saved/notes.txt", "remember this")
```

### keeping your files on a USB stick

The system can also keep the folder `saved` on a USB stick with a FAT32 file system. Add `usb` to `SERVICES`, make the disk as above, and copy it to the
top folder of the stick with the name `ghul-os.files`. The system only writes to the blocks of that file. If there is a second disk too, it uses the
disk instead of the stick.

In QEMU, you can use an image of a stick. This makes one that contains the disk:

```sh
services/usb/test.sh make out/stick.img out/saved.img
```

Then add `STICK=out/stick.img` to the `run.sh` command.

## running your own program

You write a program in ordinary ghūl. This one is `tests/programs/hello`:

```ghul
use default

write_line("hello from a program")
```

To build it into a kernel that runs it and halts:

```sh
RUN=tests/programs/hello PROGRAM=tests/kernels/program ./build.sh
./run.sh
```

You can also put a program on the shell's disk as a tool, and call it from the prompt. The comments at the top of `build.sh`, `run.sh`,
`files/image.sh` and `shell/system.sh` list what each one can do.

## testing

```sh
./test.sh                      # build and boot the system once for each test
./test.sh works/list links     # only these tests
COLLECT_EVERY=1 ./test.sh      # collect garbage at every allocation, which is slow
RACE_DELAY=100 ./test.sh       # wait for up to 100 microseconds at places where processors could race
FUZZ_SECONDS=600 TIMEOUT=700 ./test.sh smp-4-fuzz  # make random system calls for 10 minutes
files/test.sh                  # the file format, on Linux. format/, bigint/, fonts/, examples/, network/, requests/, proxy/, remote/, src/ and services/console/ have one too
compiler/test.sh               # compile a program on the system
shell/test.sh                  # type lines into the shell
```

`test.sh` takes about 10 minutes on 4 processors the first time. After that it only builds what has changed, and takes about 4 minutes.
With more processors, set `JOBS` to run more than 4 tests at once. The last two scripts build the compiler for the system first, if `out/compiler` doesn't have
it. Set `KVM=1` to make any of them faster.

## finding your way around

[docs/how-it-works.md](docs/how-it-works.md) explains how processes, calls, devices, files and the shell work.

| folder | what is in it |
|---|---|
| `src/` | the kernel |
| `machine/x86-64/` | what depends on the processor: booting, page tables, interrupts, and `sin`, `pow` and the like |
| `program/` | what every program is built with: how it starts, allocates memory and makes calls |
| `common/` | what the kernel and programs share: exceptions, fault reports and text |
| `services/` | the display server, the console, terminal windows, the disk, USB and network drivers, the file system, and `first`, the init process that starts them |
| `shell/` | the shell |
| `explorer/` | the file explorer |
| `tools/` | programs that the shell starts for you: the text editor, the coding agent and one that reads PNG files |
| `compiler/` | building the ghūl compiler as a program for the system |
| `library/` | `IO.File` and the rest of ghūl's file library, using the file system service; and `Pictures.show`, for pictures among the console's text |
| `sdk/` | a manifest for a program in another repository. If your project depends on it, `ghul build` can check your program |
| `connection/`, `format/` | calls between processes (IPC), and the serialization format |
| `files/` | the on-disk format of the file system, described in [files/FORMAT.md](files/FORMAT.md), and a tool that makes disk images |
| `network/` | the network stack: ARP, IPv4 and UDP |
| `requests/` | a request and response protocol over UDP, with retransmission and streamed replies |
| `proxy/` | [the proxy](proxy/README.md), a Linux program that forwards requests to HTTP services |
| `file-server/` | [the file server](file-server/README.md), a Linux program that lets ghul-os use the files in one directory |
| `screen-stream/` | [recording the screen](screen-stream/README.md): the encoding, and a Linux program that saves recordings |
| `remote/` | [remote programs](remote/README.md): the protocol, and the viewer that shows a program from a Linux computer in a window |
| `fonts/` | Fira Code at five sizes for a screen, described in [fonts/FORMAT.md](fonts/FORMAT.md), and the tool that makes them |
| `windows/` | windows on the screen for programs that use [ghul-gui](https://github.com/ghul-lang/ghul-gui) |
| `examples/` | small programs with windows, which are on the disk too: a clock, pendulums, an order form, a monitor for the processor and memory, the ghūl logo, a calculator, a calendar, a timer, a game, a reader for text and Markdown, sticky notes, and graphs of the processor's sensors |
| `monitor/` | the manifest of the monitor that `monitor()` opens. Its source is in `examples/monitor/` |
| `bigint/` | arithmetic on whole numbers of any size |
| `tests/` | the tests. `test.sh` lists them |
| `release/` | packing the system for a release or a real PC, and the script that starts it in QEMU |
| `probes/` | features of ghūl that don't work in the kernel yet. `probes.sh` tries them |

Each folder with something to build has a `ghul-project.json` that lists its sources. Both the scripts and the editor support for ghūl read it.

## license

[MIT](LICENSE), except for the `.font` files in `fonts/`, which are made from Fira Code and are under the
[SIL Open Font License](fonts/OFL.txt).
