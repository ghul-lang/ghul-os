# how ghul-os works

ghul-os has a microkernel. The kernel, in `src/`, takes over from the UEFI firmware. It does the scheduling, virtual memory, inter-process
communication (IPC) and access to devices. It is ordinary ghūl, with ghūl's garbage collector and an unwinder of its own for exceptions.
The disk driver, the file system, the display, the console and the shell are processes in user mode. If something goes wrong in the kernel,
it writes a report to the first serial port and to the screen, and halts.

## processes

Each program runs as a process, in user mode, with its own address space, heap and garbage collector. The scheduler is preemptive. It shares the
processors [fairly between programs](#scheduling), however many processes each one starts.

The kernel starts every processor that the firmware lists in its ACPI tables. In the releases, they all run processes.
`build.sh` has the setting `SMP` for that. Its default is that only the first one runs processes, and the others halt. The kernel has one lock, the big kernel lock: a processor takes it when it
enters the kernel, and releases it when it returns to a process or halts. The scheduler has one list of processes for all the processors. When
a process becomes ready, the scheduler wakes an idle processor. If possible, it picks one in a core that isn't busy.

If a process causes a fault, makes an invalid system call or uses more CPU time than its limit, the kernel terminates it, reports why, and
carries on. The executables of the first processes are in the kernel's image. Processes can start others from files.

If the processor has SMEP and UMIP, the kernel turns them on. With SMEP, the kernel can't execute code in a process's memory. With UMIP, a process can't read
the addresses of the kernel's descriptor tables. If the processor doesn't have one of them, the kernel runs without it and says so when it starts. The
page tables also protect the kernel from its own mistakes: its code and its constants are read-only, and it can't execute anything except its code.

The kernel also counts the time for which each processor is idle. `Totals.read` (`program/totals.ghul`) returns those times, their average and
the time since the kernel started, and how much memory the machine has and how much of it is free. Any process can call it.

`ProcessList.read_all` (`program/process_list.ghul`) returns the processes, with their names, states, CPU time and memory. A process can only list
itself and its descendants, unless it has the handle `processes`. The kernel gives that handle to the first process, which passes it to the session manager.
The session manager only passes it to the monitor that `monitor()` opens (`session-manager/processes.ghul`). It compiles the monitor in `examples/` from source that
other programs can change, so that one doesn't get the handle. The handle is read-only: to terminate a process, you still need a handle for that
process. The kernel rounds the times down to 10 ms, so that a process can't use them for precise timing of what another one does.

The parent chooses a process's name. `FileSystems.load` sets it to the path of the executable. For a program that the shell compiled, the shell
sets it to the path of the source. The parent can change the name later with `rename` (`program/processes.ghul`), because the system call for that
needs the handle that only the parent has. A name is printable ASCII, and has a question mark in place of any other character. The maximum length is 64
characters, and `start` and `rename` cut a longer name to its last 64.

The compiler runs as several processes, and the session manager and the shell name each one after what it does:

| name | process |
| --- | --- |
| `build server` | stays running, and compiles lines and programs for all the shells |
| `analyser: shell` | the [analyser](#the-analysers) for the lines of the shell on the console. For another shell, the name has the title of its window, such as `analyser: shell 2` |
| `analyser: /examples/clock` | the analyser for that project |
| `analyser: spare` | an analyser that doesn't have a project now |
| `compiler: /examples/clock` | compiles that program and exits. The shell only starts it if the build server can't compile the program |
| `compiler: a line` | compiles a line and exits, if the build server can't |

At most once a minute, and only if processes have used the processor for at least 3 seconds since the last time, the kernel writes three lines
that start with `scheduler:` to the [log](#the-log) (`src/scheduler_times.ghul`). The lines say for how long 0, 1, 2 or more processes could run at once, how
long processes waited after they became ready, and how long the kernel itself ran. The kernel's time is divided into messages, switches
between processes, clearing and copying memory, and the rest. If several processors run processes, there is another line for each processor.
It includes how long the processor waited for the kernel lock.

### scheduling

The scheduler uses fair group scheduling. Each group of processes gets an equal share of the processors, and the processes in the group divide that share
equally. A process is in the same group as its parent, so a program that starts 50 processes gets as much time as a program that only has one.
Each service has a group of its own, and so has each program that the session manager starts.

There isn't a limit on how much a group can use. If the other groups don't need all of their shares, the rest goes to any group that can use it. A group doesn't
have to make up for that time later.

The scheduler keeps a virtual time for each group and each process. A virtual time is the processor time that the group or process has used. The scheduler picks
the group with the least virtual time, then the process with the least virtual time in that group, and runs it for a time slice of up to 10 ms:

- a group or a process can't save up time by waiting: when it is ready again, it is at most one time slice behind the others
- a new group starts level with the other groups. A new process starts level with the others in its group, or with its parent if that has used more
- when a process becomes ready and its group is at least 2 ms behind the group of a running process, that process's time slice ends early, but not before it has run
  for 2 ms. If the two processes are in the same group, the scheduler compares the processes instead of their groups

A parent can only start a process in a new group if it has the right to do that. Otherwise, a program could get more time by starting many groups. The kernel
gives the right to the first process, which gives it to the session manager. An ordinary program can't ask the session manager to start others. Code that the coding
agent evaluates has a group of its own, and so does the program that the code runs with `run`, but the session manager only runs one of each at a time.

### starting a process

A process starts a child process with `Processes.start` (`program/processes.ghul`). `FileSystems.load` reads the executable from a file. The
parent decides:

- the child's arguments, a list of strings of at most 64 KB in all. The child reads them from `Program.arguments`
- which services it can call, and which ports it receives calls at
- which devices are assigned to it
- its limits for memory and CPU time
- whether it is in a [group](#scheduling) of its own, if the parent has the right to decide that

This is capability-based access control: a process can use only the resources that it has a handle for. The child's CPU time is taken from
the parent's quota until the child exits, and the memory that the child uses counts towards the parent's limit too. So a process can't get
more by starting others.

### memory limits

The system starts one process, [the session manager](#the-session-manager), with all the memory that is left. The shells and all the programs that you
start share that memory, because the session manager starts them.

When a process allocates memory, the kernel adds the size to what the process uses, then to what its parent uses, and so on up to the first
process (`src/processes.ghul`). If that would put any of them over its limit, the allocation fails. The kernel only grants an allocation if
there is physical memory for all of it, and subtracts it again when the process frees it. The physical memory can be in up to 64 pieces.

A process is also charged for its page tables, except for the first 16 KB. Each 2 MB of its address space that has something mapped needs a
page table of 4 KB, unless the kernel can map all of it with one large page. So memory that the process uses costs about 0.2% more than its size.
The kernel frees a page table when nothing is mapped with it any more, and the process can then use the addresses again (`src/addresses.ghul`).
Shared memory and the screen's framebuffers need page tables in each process that maps them. An allocation fails if there isn't enough memory
for the page tables, and the message that the program shows then says how much they need.

A memory limit is optional. A process without one can use whatever its parent has left, and the kernel grants allocations in the order that they
arrive. A limit is the most that a process can use, but the kernel doesn't guarantee that much. The limits of a process's children can add up to
more than its own limit, so an allocation can also fail because other processes are using the memory. To guarantee a child some of its memory, the parent
reserves it when it starts the child (`LIMITS` in `program/processes.ghul`). The reservation counts towards the parent's limit from the start,
even while the child uses less. If the parent doesn't have that much left, the child doesn't start. A process can also keep part of its limit
for itself with `SystemCalls.keep_memory`, and then its children can't use that part.

A process can ask the kernel for an event when its children are short of memory (`SystemCalls.watch_memory`, and `src/short_memory.ghul` in the
kernel). The event arrives when less memory is left than the process asked to be told about, or when an allocation of a child fails. The process
can then end some of its children. Meanwhile, the child tries again for up to 5 seconds.

If a program can't allocate memory, the garbage collector runs and tries again. If that fails too, the program shows `out of memory` and exits.
Its exit status is 2 if it reached its own limit, and 3 if there was less memory left than its limit allows.

The kernel tells the parent the exit status of each child. A process can terminate its children, and the kernel terminates any that are
still running when their parent exits.

### checkpoints

A process can make a checkpoint of its state and later roll back to it (`program/checkpoints.ghul`, and `src/checkpoints.ghul` in the
kernel). Rolling back restores the process's private memory and registers, and `Checkpoints.create` returns a second time, with the reason. A
process rolls back when:

- it asks to
- it exits, or the kernel would have terminated it for a fault
- it has used the CPU time that it set as the limit for the checkpoint
- its parent asks for that

A process can also commit its changes with `Checkpoints.commit`, which discards the checkpoint.

Rolling back only undoes changes to the process itself. If it wrote a file, the file stays written. The kernel closes handles that the
process was given after the checkpoint, and opens again those that it closed. It doesn't return a handle that the process passed to another
process and no longer has. If the process made a service after the checkpoint and passed it on, calls to that service fail with `CLOSED`.
The process doesn't get the replies to calls that it made after the checkpoint. If the reply to an earlier call arrived after the
checkpoint, the kernel delivers it again. A process can't make a checkpoint while a device is assigned to it, while it has a child
process, or if there isn't enough memory for the page tables. A checkpoint needs more of them because the kernel has to protect each 4 KB page by
itself, so it splits large pages.

Checkpoints are copy-on-write: the kernel copies a page the first time that the process writes to it after a checkpoint. The copies count
towards the process's memory limit. When the process rolls back, the scheduler restores its pages in time slices and copies them without
the kernel lock, so other processes can run meanwhile. `tests/time-checkpoints` measures how long making a checkpoint and rolling back take.

### dynamic loading

A process can load a module into its own address space with `Modules.load` (`program/modules.ghul`), and run it. A module is an executable
that can only run in a process that started with its base program. The compiler builds a module in the same way as its REPL builds a cell,
which is a line that you type. To the compiler, the base program is the first cell. `build_modules` in `tools.sh` builds a base program and
its modules. A module uses the process's heap, garbage collector, types and variables, and those of the modules that were loaded before it.
An exception can pass from one to the other.

The compiler links each module at a fixed address of its own. If something is already mapped at that address, the kernel refuses to load
it, and the process stays as it was. A process can't unload a module, but rolling back to a checkpoint removes the modules that it loaded
after the checkpoint.

The base program includes more of the runtime library than other programs do, because modules can use any of it. Some of that library
calls functions that this system doesn't have, such as those for sockets. If a process calls one, it terminates with an error that names the
function (`machine/x86-64/session/session.s`).

## calls

### system calls

A process puts the number of a system call in `rax` and up to three arguments in `rdi`, `rsi` and `rdx`, and runs the `syscall` instruction.
The kernel returns the result in `rax`. The number is 256 times the version of the system call interface, plus the number of the call. The
version is 2. `src/system_calls.ghul` lists them.

### calls between processes

A process calls another by IPC, through a handle that it was given when it was started. The arguments and the reply are ghūl values.
`connection/` and `format/` serialize and deserialize them, together with descriptions of their types, so programs that were built with
different versions of a type can still call each other. The kernel copies the bytes of a message and doesn't read them. The kernel's part is
in `src/messages.ghul`. The user-mode part is in `program/messages.ghul`. Calls are asynchronous: it returns the reply as a future.

A client can have 32 connections to a service (`Connections.MAX_CONNECTIONS`), unless the service sets another limit, so one client
can't use up the connections that others need. The service counts connections by the handle that they were made through. If a process
passes its own handle on, the two share its 32.

### shared memory

A message can have at most 64 KB, and the kernel copies it. To share more than that, such as a picture, two processes can use shared
memory. One makes a region with `Shared.make` (`program/shared.ghul`) and sends its handle in a message. The other maps it with
`Shared.open`.

- Every process that has the handle can map the region, read and write all of it, and pass the handle on. The kernel doesn't synchronize
  access to it, so the processes have to do that themselves, for example with a call and its reply.
- The region counts in full towards the memory limit of every process that has it mapped. If that would put a process over its limit, it
  can't map the region.
- The kernel frees the region when every process that mapped it has unmapped it or exited. If the process that made it exits or is
  terminated, the others keep it. A handle by itself doesn't keep the region.
- Rolling back to a checkpoint doesn't change what is in the region, because other processes use it too. If the process unmapped the region
  after the checkpoint, the region is mapped again at the same address. If it mapped one after the checkpoint, that one is unmapped.

## devices

The kernel enumerates the devices on the PCI bus. It has drivers for the serial port, the PS/2 keyboard and mouse, and the screen's mode and
framebuffers. All other drivers run in user mode. A process that starts a driver can assign a device to it. The driver can then use the
device's memory-mapped registers and a buffer for direct memory access (DMA), and the kernel notifies it of the device's interrupts
(`src/devices.ghul`).

While a device or the serial port is assigned to a child process, its parent can't use it. The parent gets it back when the child exits or
closes its handle (`src/assignments.ghul`).

If a service ends, the first process saves the files if it can, ends the other services and the session, and starts all of them again
(`services/first`). It restarts all of them because a handle can't be redirected to a new process, so the clients of a failed service can't
carry on. Only the disk service for a disk in memory keeps running, because what was written to that disk would be lost. The console then
shows which service ended. If services or the session fail three times in a minute, the first process exits and the machine stops. The
reason stays on the screen until the machine restarts, because the kernel draws its own text on the screen, and also what the first process
writes to the serial port.

DMA can write to any physical memory, so a driver could change any other process or the kernel. An IOMMU can prevent that, but the kernel
doesn't use it yet.

The kernel gets a linear framebuffer from the firmware, with 32 bits for each pixel. If the firmware chose a width
of 1280 to 1920 pixels, the kernel keeps its resolution. In a virtual machine, it also keeps a higher resolution. Otherwise it asks for 1920x1080, or for the largest that the firmware has up to
1920x1200. A process can assign the framebuffer to its child in the same way as the serial port, and the child then draws by writing to it
(`src/screen.ghul`, `program/screen.ghul`). Some machines don't have a framebuffer like this, and on those a process can't get a handle for
one.

The kernel also draws its own text on the framebuffer, because many PCs don't have a serial port. The text says what
the kernel finds as it starts, and has its reports of faults (`src/kernel_text.ghul`). It stops drawing when a process maps the framebuffer. If that process is terminated, or the
kernel halts, the kernel clears the screen and shows the last of its text again.

The kernel looks for a PS/2 controller, which virtual machines and many laptops have. A process that the keyboard is assigned to gets its
scan codes (`src/keyboard.ghul`). The mouse is on the same controller, and the kernel assigns it separately (`src/mouse.ghul`).
The kernel also detects whether the mouse has a wheel. A mouse with a wheel sends packets of four bytes instead of three.

The USB service (`services/usb`) is a driver for USB keyboards and mice. `services/first` starts one for each USB controller that follows the
xHCI standard, if the kernel's image contains the service. It translates what the devices send into the codes that a PS/2 keyboard and mouse
send, and passes those to the display service, which only accepts them from a driver. You can plug a keyboard or mouse in at any time, into
the computer or into a hub (`services/usb/hub.ghul`).

The driver reads a mouse's report descriptor (`services/usb/mouse_layout.ghul`) and uses the report protocol, because many mice leave their
wheel out of the simpler boot protocol. If it can't use the descriptor, it uses the boot protocol, and the log says why. Keyboards always use
the boot protocol.

Some mice and trackpads can report less than one step of the wheel. Their report descriptor then has a resolution multiplier, which the
driver sets to its maximum. The driver sends the display service the wheel's movement in parts of a step: 120 parts are one step of an
ordinary wheel.

The driver also supports QEMU's USB tablet, which sends the position of the pointer instead of how far it moved. The pointer of the system
then follows the host's pointer, and QEMU doesn't have to grab the mouse. The driver recognizes the tablet by its vendor and product
IDs, and passes the position to the display service.

The same service drives USB sticks (`services/usb/stick.ghul`). It looks for the file `ghul-os.files` in the top directory of a stick's FAT32 file system
(`services/usb/fat.ghul`), and provides the blocks of that file to the file system as a disk. It doesn't write to any other blocks, so it can't
damage the other files on the stick, and it doesn't change the FAT32 file system itself. After you unplug the stick, the file system
can't use that disk again, because something else could have changed the file in the meantime. When you plug a stick in again, the next use of
`saved` opens the file system on it from the start, with the same checks as when the system starts. Changes that weren't saved are lost, and a
handle for a directory in the old `saved` stays unusable.

## files

The disk is a virtio block device, which QEMU and other virtual machines provide. `services/disk` is its driver, and `services/files` is the
file system.

If the kernel's image contains a disk image, the system uses that instead, and ignores the machine's disks. The disk service then keeps each
changed block in memory (`services/disk/memory.ghul`), so changes are lost when the machine stops.

If there is a second virtio disk, or a USB stick with the file `ghul-os.files`, the file system shows its files in the directory `saved`. Each disk
has its own driver process and its own commits, so a slow disk doesn't delay the other one. You can't move a file from one disk to the other, but you can copy it.

A process is given a root directory, as a handle to the file service. It can use what is in that directory, and can't use anything above it.
It can pass on a directory inside its own, either read-only or writable.

The file system caches writes. It commits them to the disk when a process calls `save`, or about a second later without it. Commits are
atomic: if the machine loses power, the disk has everything as it was at one commit, and never only part of a commit. Every block has a
checksum, so if the disk returns corrupt data, the process gets an error. [files/FORMAT.md](../files/FORMAT.md) describes the format.

## the network

The network service (`services/network`) is the driver for a network interface card (NIC). It can use virtio-net, which QEMU and other virtual
machines provide, or an Intel 82576 or I211. The I211 has been tested on one PC. The 82576 and virtio-net have been tested only in QEMU. If
the machine has any of those NICs, and the kernel's image has the service, the first process starts it. The service uses the first NIC that
has a link.

The file `network` on the disk has the computer's IPv4 address and prefix length, the gateway, and the proxy's address and port:

```
address 10.0.2.15/24
gateway 10.0.2.2
proxy 10.0.2.2:4680
```

The first process also uses those addresses if the file isn't there, because they are the ones for QEMU's user-mode network.

If the disk is in the kernel's image, as it is on a real PC, the first process gets the settings from the file `ghul-os.network` in the top
folder of a USB stick instead. The USB service reads the file when it finds the stick, and the first process asks each USB service for it. If a
stick doesn't have the file, or the settings are wrong, the first process writes the reason to the console and doesn't start the network service. If the only thing wrong is a name that it doesn't know,
it ignores that line and writes a warning, so a file with settings for a newer version of the system still works.

The USB service also reads `ghul-os.settings` from the stick, for itself (`services/usb/settings.ghul`). Each `invert-wheel` line has the vendor and the product of
a mouse, and the service changes the sign of the wheel's steps in that mouse's reports before it sends them to the display service. It ignores the lines that
it can't use, and writes the reason to the log.

The `time-offset` line says how far local time is ahead of UTC. The first process asks each USB service for it before it starts the shell, and gives it to the
kernel with `SET_LOCAL_OFFSET`, which needs a handle for the kernel's image. The kernel's own clock stays in UTC. When a program starts, `Program.start`
asks the kernel for the offset and sets `Time.DateTime.local_offset`, so `Time.DateTime.now` is local time and `Time.DateTime.utc_now` isn't affected.

A process that has a handle for the service can open UDP sockets, and send and receive datagrams (`services/network/sockets.ghul`). When the
process closes its connection or exits, the service closes its sockets.

Each socket has a receive queue of up to 64 datagrams, and all the queues together can have up to 4 MB. The service drops any other datagrams that
arrive. When the queues have 4 MB, each of them can still have one datagram, so a process that doesn't receive its datagrams can't stop the others. With
4 MB in the queues, the service uses about 15 MB of memory. Its limit is 64 MB, and the first process reserves all of it.

`network/` has the network stack: ARP, IPv4 and UDP. It doesn't use the kernel, so `network/tests` can test it on Linux. It uses the NIC
through the trait `Card`, which each driver implements. The stack ignores packets that are too short, have a wrong checksum, or are
fragmented.

### files on another computer

[The file server](../file-server/README.md) is a Linux program that serves one directory. If the network settings have its address and key, the first
process starts the mount service (`services/mount`). The file service then has another directory at the top, `/dev-box`, and passes the operations
on paths in it to the mount service. A program can use the files there like any others.

- **The first process sends the key to the mount service in a message.** It isn't one of the process's arguments, because any program can read those.
- **Requests use the same protocol as the proxy's,** with an HMAC-SHA-256 authentication code on each packet. The server runs each request at most once.
- **The mount service caches directories and files,** up to 32 MB of files, and doesn't check whether they have changed. `remount()` clears the cache. Until
  then, `run` and `start` use the version of a program that was read first.
- **The mount service sends a whole file when a program closes it,** or about a second after a write if the program keeps it open. The request has the file version that the
  change is based on. If the server's file has another version, the server refuses the request, and closing the file fails.
- **The server writes a new file beside the old one and then renames it,** so a reader never gets part of a file.
- **After a request times out, the mount service fails every operation at once,** and tries the server again each second. That way, programs don't wait for each file in turn.

### programs on another computer

[A viewer](../remote/README.md) shows a program that runs on a Linux computer in a window. `remote("browser")` asks the session manager to start one
(`session-manager/remote_programs.ghul`).

If the network settings have a server's address and key, the first process gives the session manager two more handles: one for the network service, and
`remote`, whose only operation returns the addresses and the keys of the servers. The session manager passes both to each viewer and to no other process, so the programs
that you run still can't use the network.

The viewer has a task that receives packets and decodes them into the window's surface, and another one for input, so what you type doesn't wait for
the picture. It blocks until a packet, an input or a timer arrives. `receive_all` returns all the datagrams that are waiting, so many packets need only one call
to the network service.

### HTTP requests through a proxy

The network service has a second port, `proxy`. A process with a handle for it can send requests to HTTP services through
[the proxy](../proxy/README.md), but can't use the network for anything else (`services/network/proxy.ghul`). The first process gives the handle to the
session manager, which gives it to every shell. A shell gives it to the process that runs the lines you type and to the text editor.

A request has the name of a service and up to 4 MB, and the response is streamed back. UDP can lose, duplicate or reorder datagrams, so
`requests/` has a stop-and-wait protocol on top of it:

- **Only ghul-os has a retransmission timer.** Each request has one message in flight at a time. If the proxy doesn't respond, ghul-os retransmits after 100
  ms, with exponential backoff up to 1 second. If the proxy doesn't respond for 10 seconds, the request times out.
- **Every part has a sequence number,** for the request and for the response, so both sides can ignore duplicates.
- **The proxy forwards a request at most once,** because a request can cost money. The proxy chooses a random number when it starts, and every packet
  has it. If the proxy was restarted after it received a whole request, the request fails, and the process decides whether to send it again.
- **Flow control is for each request.** The network service buffers 32 parts of the response. The proxy buffers up to 1 MB more, and then stops reading from the HTTP
  service. A process that reads slowly only delays its own response.
- **If a process cancels a request or exits,** the proxy closes its connection to the HTTP service. The proxy also does that if it doesn't receive anything for
  the request for 30 seconds.

This code doesn't use the kernel either. `requests/tests` runs both sides on Linux, with a simulated network that loses, duplicates and reorders packets.

## booting

The kernel starts one process, `services/first` (`src/system/system.ghul`), which is the system's init process. The kernel gives it the
serial port, the framebuffer, the keyboard, the mouse, every device that it found, a view of the executables in the kernel's image, and the rights to list all processes
and to read the log. The init process:

1. starts the display, the console, the disk driver and the file system from the image, and assigns them their devices. It doesn't start the
   display if there isn't a framebuffer
2. reads the file `start` on the disk. Its first line is the path of a program, then the program's arguments, separated by spaces.
   On a system disk, that program is [the session manager](#the-session-manager)
3. starts that program with the services `console`, `files` and `display`, and reserves all the memory that is left for it. If the second line of
   `start` is `restart`, it starts the program again when that fails
4. commits the file system and exits when that process exits. The machine then halts

Most tests don't boot the system like this. In those, the kernel starts the processes itself, so that it can check what happens to them, and
that it has all its memory back afterwards.

## the display

The display service (`services/display`) is the display server. The framebuffer, the keyboard and the mouse are assigned to it. A process
that is given the service `display` can open windows, draw in them and read input events:

```ghul
let view = (await Displays.open(Program.service("display"), "Orange", Displays.Size(500, 300)))!
let surface = view.surface

for x in 0..500 do
    Ghul.Interop.write(surface.address, x * 4, surface.pixel(255, 160, 0))
od

await view.show(Displays.Area(0, 0, 500, 300))
```

A surface is the pixel memory that a program draws a window in. The process shares it with the display. `show` copies the area that you name to the framebuffer. `inputs`
waits for input events: a key or button is pressed or released, the mouse moves, or you ask to close the window
(`services/display/display.ghul`). Each step of the mouse wheel is a press and a release of button 4 or 5, as in X11. A process that calls
`take_scroll` gets `SCROLL` events instead, which have the distance in parts of a step. The display adds up the `SCROLL` events that a process
hasn't read yet.

Each view is a window, with a title bar and a button that closes it. The console's view is the background: it fills the screen above the dock, behind the
windows, and doesn't have a frame. There can be 16 views, including the console's, if there is enough memory for their surfaces. The windows
of a [group](#groups-of-windows) count as one.

One window at a time has the keyboard focus, and its title bar is green. A new window opens in front of the others and gets the focus, except
for a program that [the coding agent](#the-coding-agent) runs. If you
click a window, it comes to the front and gets the focus. A process can do the same with its own window, by calling `bring_to_front`. If you click the console, you can type there, and the windows stay in front of it.
To move a window, drag its title bar. If a window that has the focus closes, or its process exits, the one that is then in front gets the
focus. The mouse wheel scrolls the window under the pointer, even if another one has the focus.

You can resize some windows, which have a button to maximize them. Drag the right or the bottom border, or the corner between them. An outline shows the
new size until you release the button. The display then sends the process an event with that size, and the process calls `resize` for a surface
of the new size and draws in it. The window keeps its old size and surface until the process calls `show`. If there isn't enough memory for
the new surface, the window keeps its size, and its title bar is amber and shows a message until you click the window.
A process can also call `resize` when the user hasn't resized the window. If the window grows past the right or the bottom of the screen, the
display moves it so that it fits.

A process can open a window without a frame, with `open_with`. It then draws everything in the window itself, and has to handle closing it. It
calls `drag` when the user presses the button on the part that they can move the window by. The window then follows the mouse until they release
the button. The process can also choose where a window opens, and call `move` to put it somewhere else. The display keeps part of each window
on the screen. A window that was opened with `open_with` gets the events `FOCUSED`, `UNFOCUSED` and `MOVED`.

A window without a frame doesn't have to be a rectangle: the clock is round. If a process asks for `has_alpha` when it opens the window, the
fourth byte of each pixel in the surface is its alpha. If that is 128 or more, the display copies the pixel to the screen. Otherwise it draws
what is behind the window, and that also gets the clicks. A pixel can't be partly transparent. The display goes through the surface line by line,
and only copies the pixels that are there, so the window doesn't flicker. It doesn't read the alpha of other windows.

### groups of windows

A process can put windows in a group, as `notes` does with its notes. The group has one entry in the dock. If you click a window of the group, only that
window comes to the front. If you click the entry, all of them do, in the order that they were in. If the group is in front already, the display
minimizes it. If you minimize one window, the others are minimized too. A group can have up to 24 windows.

To open a window in a group, the process calls `group` for one of its views. That returns a new handle for the display service, and
each view that the process opens through that handle is in the group. Another process can't add a window to the group, unless it is given the handle. A program that the coding
agent runs can't have a group.

### maximizing

To maximize a window, click the button with the square, double-click the title bar or press Alt-F10. Do the same again to restore it. The process gets the
same event as when you drag a border, and the window changes when the process shows a surface of the new size. A maximized window doesn't
have a border, and you can't resize it until you restore it. If you drag its title bar, it gets its old size back and follows the mouse.

### tiles

You can also put a window in a half or a quarter of the screen, if you can resize it:

- Drag it by its title bar to the left or the right edge of the screen for that half, or to an edge near a corner for that quarter. The top edge
  maximizes it. An outline shows where the window will go, until you release the button
- Hold the button with the square. A grid opens, with a cell for each half and quarter, and one in the middle that maximizes the window. Move the
  pointer to a cell and release the button
- Press Ctrl-Alt with an arrow key for the half on that side. A second arrow makes it a quarter: left and then up is the top left one. The
  arrow back from a half restores the window

To take a window out of its tile, drag it away by its title bar, and it gets its old size back. If you resize it by its border instead, it stays where it is. For the
process, a tile is the same as any other size: it gets an event, and the window changes when it shows a surface of that size.

A window in a tile is never smaller than the minimum size that its process chose. If that is larger than the tile, the window starts at the same corner of the screen
and covers part of the tiles beside it. The tiles are in `services/display/tiles.ghul`. A process can't find out where the windows of other processes are.

### the dock

The dock is a strip along the bottom of the screen, which windows can't cover. It has an entry for the console and one for each window or group, in the
order that they were opened. An entry is as wide as its thumbnail and its title, and shows up to 16 characters of the title. If the entries don't fit, those
of programs that draw their own thumbnail lose their titles, because they are easier to recognize. If that isn't enough, all of them do. If you click an entry, its window comes to the front and gets the focus. If the window has the focus already, the display minimizes it.
If you click the console's entry, the display minimizes all windows. If they are all minimized already, it restores the ones that it minimized the last time.
You can also minimize a window with the button with the line in its title bar, or with Alt-F9. To restore it, click its entry.

Each entry has a thumbnail of its window, which the display makes from the window's surface. It is at most 64 by 40 pixels, or twice that on a screen that is at least 2560 pixels wide. When a process shows
a change, the display makes the picture again, but at most once a second for each window. Each pixel of the picture is the average of up to 16 pixels
of the surface. The code is in `services/display/small_picture.ghul`.

A program can draw the thumbnail itself, as the clock and the monitor do. It opens its window with `WindowFeature.THUMBNAIL`, and gets the event
`THUMBNAIL` with the size of the place in the dock, in pixels. It then draws an image of that size, or a smaller one, and calls `present_thumbnail`. The display copies the image
to the dock without scaling it, whether or not the window is minimized. The program decides how often the thumbnail changes, up to 10 times a second. If
it draws more than that, the display leaves some out, but always shows the last one. If the
image is narrower than the place, the entry becomes narrower too, as the clock's does.

A minimized window keeps its surface and its size, and its process keeps running. If the program draws its own thumbnail, it gets the event `MINIMIZED`, and later
`RESTORED`. It can stop drawing the window's contents in between. While it is minimized, `show` waits until a second has passed since the last call,
so a program that draws in a loop draws only one picture a second and uses less CPU time. `present_thumbnail` doesn't wait. If a window is only
covered by others, `show` waits for 16 milliseconds.

Except for the thumbnails, frames and the dock consist only of filled rectangles and characters, in six colors. The colors and the sizes are in `services/display/style.ghul`.

On a screen that is at least 2560 pixels wide, the display shows each pixel of a window's surface as a square of four pixels, so that windows
aren't too small. A process can ask for a window that has a pixel for each pixel of the screen instead, and draw everything twice as large. The
picture is sharper then. All the examples do that, by opening their windows with `WindowFeature.SHARP`.
On such a screen, the text in widgets, title bars, terminal windows and the console is 32 pixels high at first. If your program draws text itself,
use the window's `text_height`, multiplied by its `scale`.

You can also use these keys:

- Alt-Tab goes to the next window that isn't minimized, or to the console after the last one
- Ctrl-Alt with a function key goes to one of them: F1 for the console, F2 for the window that was opened first, and so on. If the window is minimized, this restores it
- Ctrl-Alt-D does the same as a click on the console's entry in the dock
- Alt-F4 asks the program to close its window, as the button does
- Alt-F9 minimizes the window
- Alt-F10 maximizes the window, or restores it
- Ctrl-Alt with an arrow key puts the window in [a half or a quarter of the screen](#tiles)

`services/display/windows.ghul` decides which window an event is for, and which parts of the screen to draw again. It doesn't use the kernel, so
`services/console/tests` can test it on Linux. The display draws the parts that changed, at most once every 16 milliseconds, and copies only the
pixels that you can see.

If the graphics card can switch between two framebuffers, the display uses page flipping. It draws in the back buffer, and then asks the kernel to
make that the front buffer, so you never see a window that is only partly drawn. The other framebuffer is then the back buffer. It doesn't have
the last changes yet, so the display draws those again too (`services/display/back_buffer.ghul`). Page flipping works on two kinds of card:

- Intel HD Graphics 6000, if the kernel set the size of the screen itself (`machine/x86-64/intel_framebuffers.ghul`). The card flips
  at the next vertical blank, and the display waits for that before it draws again
- the standard graphics card of a virtual machine in QEMU, if its memory has room for two framebuffers
  (`machine/x86-64/virtual_framebuffers.ghul`). It flips immediately

On other machines, the display draws directly in the front buffer. It also does that if a page flip takes longer than 200 milliseconds.

The display draws the mouse's pointer in front of the windows. The pointer appears when you move the mouse, and disappears when you press a key.
On a PC with Intel HD Graphics 6000, if the kernel set the size of the screen itself, the graphics card shows the pointer instead
(`machine/x86-64/intel_pointer.ghul`). The display then doesn't draw anything when only the pointer moves. When it starts, the kernel checks
that the card can show a pointer. If it can't, the display draws the pointer as on other machines.

If you move a USB mouse faster, the pointer moves further for the same distance (`services/display/acceleration.ghul`). It also moves further on a screen
that is wider than 1920 pixels.

The display translates scan codes into keys, with the US keyboard layout
(`services/display/keyboard.ghul`).

The shell gives the display to the programs in `tools/`, but not to the lines that you type.

### the clipboard

The display service keeps one text, which all programs share. A view's `set_clipboard` replaces it, and `clipboard` returns it. Only the view that
has the keyboard can do either, so a program in the background can't read what you copy. For any other view, both return an error. The text can be up to
1 MB long, and it stays on the clipboard after the program that copied it exits.

A program in a terminal window or the console uses `set_clipboard` and `clipboard` of the console service, which calls the display. To do that, the program has to
have grabbed the keyboard. If the system doesn't have a screen, the console service keeps the text itself.

A text can be longer than a message, so `connection/clipboard.ghul` sends it in parts.

## windows

[ghul-gui](https://github.com/ghul-lang/ghul-gui) draws buttons, text fields and other widgets in a window. A program that you start with `run`
can use it, and so can the programs in `examples/`. They have the same source as on Linux.
If a program has to do something differently on ghūl OS, put `@IF.ghul_os()` before the definition, as in `examples/monitor/machine.ghul`.

To build a program with windows yourself, add the `.ghul` files in `windows/` to your sources, and define `without_x11` in the manifest. The code
that runs before your program then makes `open_window` use the display. The process needs the service `display`. `tests/windows` is an example.

A program can open several windows, and each is a view of its own. The windows of a `WindowGroup` are in a group. `examples/notes` opens a window
without a frame for each note, with `WindowFeature.FRAMELESS`. `examples/clock` and `examples/timer` also use
`WindowFeature.TRANSPARENT`, because they aren't rectangles.

## typing at the console

The console service lets you edit the line that you are typing. The left and right arrows, home, end, backspace and delete work as usual, and
so do Ctrl-A, Ctrl-E, Ctrl-K, Ctrl-U and Ctrl-W. The up and down arrows go through the input history, which is the lines that you gave the
process before. The console keeps a history in memory for each process, until the process exits. If a process reads a line with
`read_line_once`, the console doesn't add it to the history.

Ctrl-V pastes the text on the clipboard. If that has several lines, the process reads each of them as a line of its own. The shell reads single keys instead of
lines, so at its prompt all of the text goes into the entry that you are typing, and doesn't run until you press Enter.

Ctrl-C drops the line that you are typing. Every process that was reading a line gets the error `Terminals.INTERRUPTED`. A process can also
wait for Ctrl-C with `interrupted`. This is how the shell interrupts whatever is running.

A process that completes names reads with `edit_line` instead. It can give the line some text to start with, and it gets the line back when
you press Tab as well as when you press Enter. The process can then write the choices, and read the line again with more text already in
it. In other programs, Tab doesn't do anything.

A line that is wider than the terminal can be drawn wrongly while you edit it.

A process can put the console in raw mode, as an editor does (`grab_keys` in `services/console/terminal.ghul`). It then gets every key,
Ctrl-C included, and the console doesn't echo what you type. The console buffers what other processes write until the process leaves raw mode
or exits. It also resets the cursor and colors, and leaves the alternate screen. If the process hasn't read a key for 2 seconds, Ctrl-C ends
raw mode. The shell asks for Ctrl-C to always be a key.

`IO.Keyboard` of the runtime library works this way in a program that has `library/keys/` among its sources. The program can also read lines
from standard input, which are those that you type at the console. Press Ctrl-D at the start of a line for end of file. If the parent process
gives it a service with the name `input`, the lines come from there instead (`library/keys/lines.ghul`).

## terminal windows

A program that you start with `start` has a console of its own. For each one, the session manager starts the program `services/terminal`, which is the
console service with a window in place of the screen and the serial port. The window opens when the program first writes or reads something.
It has at most 100 columns and 30 rows at first, and you can resize it. If the program has already opened a window of its own, the terminal
window opens behind it, and doesn't take the focus.

If the program shows a picture that is larger than the window, the window grows to fit it, up to the size of the screen. It moves if it
would otherwise reach past the right or the bottom edge. If you have resized the window yourself, it keeps the size that you chose.

Press Ctrl-C to stop the program, or close the window. When the program ends, the window shows its exit status if that isn't 0. The window
stays until you press a key, so that you can read what the program wrote. If the window is blank, it closes at once.

The display allows 15 windows besides the console (`MAX_WINDOWS` in `services/display/display.ghul`), and counts [a group](#groups-of-windows) as one. If there are that many, `edit`, `monitor`,
`explore` and `shell` don't start anything, and show the reason. The same is true for a program whose manifest says that it opens a window or
needs a terminal. The session manager starts any other program, because that program might not write anything. If a terminal window can't open when it is
needed, the session manager stops its program. The shell on the console then shows the program's number and the reason above its prompt.

When you resize the window, its columns and rows change. Lines that were split because they were too long are split again to fit
(`services/console/wrapping.ghul`), also those in the scrollback buffer. A program that uses the alternate screen, such as the editor, has to read the
new size and draw again.

The session manager makes the terminal's port, and gives the program one handle to it as its service `console` (`session-manager/terminals.ghul`). It uses
another handle to wait for Ctrl-C.

On a machine without a screen, these programs share the shell's console. The session manager keeps what they write (`session-manager/background.ghul`), and the
shell shows it above the line that you are typing (`shell/background.ghul`). They can't read what you type, and Ctrl-C doesn't stop them.

## the console on the screen

If the machine has a framebuffer, the console shows the same text there as on the serial port. It uses the largest font in `fonts/`
that leaves room for 160 columns, with a maximum of 16x32, or the smallest if every font is too wide for 160 columns. It has a scrollback buffer of 1000 lines.

The console is a terminal emulator. It accepts ANSI escape sequences that move the cursor, clear part of the screen, and set colors. It also
has an alternate screen for full-screen programs. `GRID` in `services/console/grid.ghul` lists the sequences. It ignores the ones that it
doesn't know.

Runs of characters such as `|>`, `->` and `=~` are drawn as one symbol (a ligature), unless the cursor is in them. A program can write
these control sequences to change that:

| Sequence | What it does |
| --- | --- |
| `ESC[?9100l` | draws every character by itself |
| `ESC[?9100h` | joins them again |

You can type at the keyboard as well as at the serial port. The console turns each key into the bytes that a terminal sends for it
(`services/console/keys.ghul`). Press Shift with page up or page down to scroll half a screen. On a machine without a
framebuffer, you can only type at the serial port.

A step of the mouse wheel scrolls three rows. A mouse or trackpad that reports less than a step scrolls one row for each third of a step. If a
program on the alternate screen hasn't asked for the mouse, it gets an arrow key for each row instead. A program that has asked for the mouse
gets only whole steps. A program can also ask for every movement of the pointer (mode 1003). The terminal then sends a report each time
the pointer is on another character. A report for a button also has the state of Shift, Alt and Control.

Press Ctrl-+ for the next larger font, Ctrl-- for the next smaller one, and Ctrl-0 for the first one again. These work in terminal
windows too. The window keeps its size, so its columns and rows change.

The console redraws at most about 60 times a second, however much a program writes (`services/console/screen_output.ghul`).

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
still open. After a block of several lines, press Enter on an empty line to run it. Tab completes a name, and F1 or Shift-Tab shows what a
name is. In a string, Tab completes a path (`shell/file_names.ghul`). If the string is the program in a call of `run`, `run_with_input`, `start` or
`start_with_memory`, it shows only directories and files whose names end with `.ghul`. The up arrow brings back what you
typed before, until the shell ends.
[The keys](https://github.com/ghul-lang/ghul-cli/blob/main/docs/repl.md#editing) are the same as in the REPL.

The shell compiles every line, except the commands that start with `:`. Functions such as `cd`, `ls` and `run` are ordinary ghūl functions in
[a library](#the-shells-functions).

`edit("notes.txt")` starts a text editor, which is [ghul-edit](https://github.com/ghul-lang/ghul-edit) in a terminal window (`tools/edit`,
`session-manager/editors.ghul`). The shell doesn't wait for it. To close the editor, press Ctrl-Q or close its window, and it asks whether to save your
changes. The system doesn't end while an editor is open. The editor can change files, but can only use the directory of the project that the
file belongs to: the nearest one above the file with a `ghul-project.json`, or else the file's own directory. The session manager
reserves 64 MB of memory for it, or 128 MB on a machine with 4 GB or more. The editor doesn't open another file if that would use nearly all of
the memory that is left, because it would lose your unsaved changes if it ran out. Its memory and its CPU time aren't limited. On a machine without a screen, the
editor uses the whole console, and the shell waits for it.

If an editor is already open on that project, `edit` shows the file there. The editor waits for the session manager's requests with the service `requests`
(`session-manager/requests.ghul`, `tools/edit/requests.ghul`). The session manager then asks the terminal to bring its window to the front. A program can't ask
its terminal to do that. If you name a directory, the editor lists the project's files.

The editor runs programs with the service `runs` (`session-manager/editor_runs.ghul`, `tools/edit/run_operations.ghul`). The session manager compiles and
starts the program as `start` does, but the program's console is a service of the session manager. The service keeps up to 64 KB of the output until
the editor asks for it. If the editor is slower than the program, the program waits when it writes. If the program reads single keys, the session manager
stops it and starts it again in a window of its own. Each editor can only run programs in the directory that it can use.

If the file's name ends with `.ghul`, the editor shows the source in color, underlines errors and warnings, and completes names. Its
[README](https://github.com/ghul-lang/ghul-edit#readme) lists the keys. The editor asks one of the analysers about the file, as [the
analysers](#the-analysers) describes. The editor process can only use the project's directory, so it also asks the analyser service for the
text of a library's file. In the editor, such a file has a path that starts with `/system/`.

`explore()` starts the file explorer, which is a process of its own (`explorer/`, `session-manager/explorers.ghul`). It can only read files. To run a
program or open the editor, it sends a request to the session manager, which does the same as for `start` or `edit`. It does this even while a shell is
running a line. The compiler compiles one program at a time, so a second request waits for the first. On a machine without a screen, `explore()`
only shows a message.

`agent("examples/clock")` starts [a coding agent](#the-coding-agent) in a terminal window. In a second argument, you can list other directories that it can read.

`ls("programs", "sort")` lists the files and directories in a directory that have "sort" in their names. To list all of them, leave out
the second argument. To list the current directory, leave out both arguments. The result is a sequence, and each of its elements has the members
`name`, `path`, `is_directory` and `length`.

`cd("programs")` changes the current directory, and `cd()` goes back to the top directory. The prompt shows the current
directory, unless it is the top one. Paths that you type start from it, both in these calls and in lines such as
`IO.File.read_all_text("notes.txt")`. A path that starts with `/` is from the top directory. A line can change the current directory too, with
`IO.Directory.set_current_directory`. The process that runs the lines has its own current directory, so the shell sends the directory with each
line, and the process sends it back afterwards. A program from `run` or `start` still starts in the directory of its source, because it can't use any other.

`run("hello.ghul")` compiles a program and runs it (`shell/programs.ghul` and `shell/runs.ghul`). The arguments after the file's name go to the program. If you
name a directory instead, the program is made of the files that `sources` lists in its `ghul-project.json`. If that doesn't list any, the
manifest of the collection that the directory is in can list them (`session-manager/pool/project_sources.ghul`). The patterns are the same as in ghul-cli, and can also name files in
other directories, as in `../clock/face.ghul`. A coding agent can't run a program with files from other directories. If neither manifest
lists sources, or there isn't one, the program is made of all the `.ghul` files in the directory and in those below it, except in hidden
directories and in those with a `ghul-project.json` of their own. A program can read what you type, and can use the screen. It can change files, but can only use the directory that its source is in. Its memory and its
CPU time aren't limited. Press Ctrl-C to terminate it, or to stop compiling it. If the exit status isn't 0, the shell shows it.

A program can only use the libraries that its manifest lists in `dependencies`. If it uses another one that the system has, the compiler reports an
error. The shell gives the compiler the names of those libraries with `--undeclared-library`. A single file doesn't have a manifest, and can use
`ghul-gui`, `ghul-raster` and `ghul-testing`.

If the program isn't in the current directory, `run` and `start` look in the directories of the search path (`shell/search_path.ghul`). Those are
`/saved` and then `/examples` at first, so `run("clock")` finds `/examples/clock` from anywhere. Tab uses them too. `search_path()` lists them, and
`search_path(["saved", "examples", "programs"])` replaces them, until the shell ends. If a path starts with `/` or a dot, as in `run("./clock")`,
the shell only looks in that place.

The shell can also call a program by name, as in `clock("10:08:36")`, if the section `shell` of its `ghul-project.json` describes that function
(`shell/manifests.ghul`, `shell/manifest_files.ghul` and `shell/program_calls.ghul`). The shell reads the manifests of the programs that are directly in the directories of
the search path. It does that when it starts, after a call of `search_path` that replaces the directories, and when you call `programs()`, which lists the
functions.

- The first time that a line contains the name of one of these functions, the shell writes the source of all of them from the manifests, and
  the compiler compiles that before the line. This takes less than a second. The compiler then treats them like the functions that you define.
- Such a function doesn't start the program itself. It sends a request to the shell (`call` in `shell/cells/steps.ghul`), and waits for the
  reply.
- For `console`, the function returns the same as `run`, and for `window` and `terminal` the same as `start`. [Those
  values](#the-shells-functions) have the program's exit status or its number.
- If you press Ctrl-C while a line waits for a program, the program ends. If the line does more than call that program, the line ends too. The
  time that a program takes doesn't count towards a line's one-minute limit.
- `opens` in the manifest decides what happens next. For `console`, the shell does the same as for `run`, and for `window` the same as for `start`. For
  `terminal`, it does the same as for `start`, or as for `run` if the machine doesn't have a screen.
- A program can't take a name that a function of the shell or a function in `use default` has. If two programs have a function with the same
  name, the first one in the search path gets it. If you define a function with the same name and parameters in a line, later lines call
  yours. If its parameters are different, later lines can call both. `programs()` lists the functions that the shell
  left out, and the manifests that it can't use.
- A program can normally only use its own directory. If the function has a parameter of type `file` or `directory`, the program can use the
  directory that you pass, or the one that contains the file, instead of its own. It can only change what is there if the parameter has `"access": "write"` in
  the manifest. `programs()` and F1 show which functions have that.

### the shell's functions

`cd`, `ls`, `run`, `exit` and the shell's other functions are in a source library, `shell/libraries/shell`. A second one, `shell/libraries/tools`, has
`files`, `find_text`, `cat` and `table`. `shell/system.sh` compiles every library in `shell/libraries`
into the base program, and each line can use their functions and types without a `use`. The rest of the shell doesn't contain a list of them. It reads
their names, parameters and doc comments from a report about the libraries (`shell/library.ghul`), which the compiler writes.

To add a function, write it in one of the files there and build the system again. To add a library, make a folder beside `shell`, with a
`ghul-project.json` and a file `namespaces`, which lists the namespaces whose functions a line can use.

You can pass variables to these functions, and use what they return:

```ghul
for name in names do run(name) od
let clock = start("examples/clock")
stop(clock)
for file in ls("programs") do write_line("{file.name}: {file.size}") od
```

- `run`, `run_with_input` and `test` return a value with the program's exit status in `status`. That is null if the program was terminated or didn't start.
- `start`, `start_with_memory` and `monitor` return a value that you can pass to `stop`. Its `number` is null if the program didn't start.
- `files` finds the files in a directory and in all those below it, `find_text` finds the lines in them that contain a text, and `table` writes any
  sequence of records as a table, as in `files("programs", "*.ghul") |> find_text("write") |> table()`. `ls` and `files` return the same type of record.
- `ls` and `files` take patterns, as in `ls("examples/*.ghul")` and `files("examples", "*.ghul")`. The shell doesn't expand `*` itself, so `:ls c*` calls `ls("c*")`.
- The text of those values is empty, because the shell has already shown the program's number or how it ended. The shell doesn't show a value whose
  text is empty.
- `ls`, `started`, `processes` and `search_path` return sequences. The text of the first three is what the shell shows for them: columns, lines or a table.
- You can pass up to 4 arguments of any type for a program, or a `string[]` with any number of them.
- A function that needs the shell itself, such as `run` or `exit`, sends it a request (`ShellRequests` in `shell/libraries/shell/requests.ghul`), and
  the shell does the work while the line waits (`shell/line_calls.ghul`). `exit` only asks the shell to end after the line.
- `:ls programs` calls `ls("programs")`. ghul-cli's REPL makes that call from the words after the name, with the types of the function's parameters, and
  the shell runs it like any other line. For this, the shell gives the REPL the functions of its libraries, of the programs and of the lines that you typed.
- The shell writes the type of a value before the value, unless the declaration of that type has the attribute `@ShowWithoutType()`, which you can use
  on your own types too. The value's static type decides this. `:type` shows that type. The compiler reports its attributes with the type.
- If a parameter takes the path of a directory or of a program, it has the attribute `@DirectoryPath()` or `@ProgramPath()`. Tab then completes
  only those.

`run_with_input("numbers.txt", "adds.ghul")` runs `adds.ghul` as `run` does, but the program reads its input from `numbers.txt`.

`test("examples/timer")` runs a project's tests. `PROJECT_SOURCES.find_tests` (`session-manager/pool/project_sources.ghul`) finds the manifest with the section `test`.
The shell compiles the source files that the manifest lists, as it does for `run`, with one more file. That file has a function with the pragma `@entry`, which runs instead of the program,
and passes the tests that ghul-testing's `DISCOVERY` finds to its `RUNNER`. `DISCOVERY` uses reflection. The base program loads the tests as a module, so
`get_types` has to list the types of modules too. Compilers before 98.8.1 don't add those.

`start("examples/clock")` starts a program too, but doesn't wait for it to end, so you can start others or run lines in the meantime
(`session-manager/starts.ghul` and `session-manager/started.ghul`). It shows the program's number. `started()` lists the programs that are still running, and `stop(1)` ends the one with
that number. A program can also end by itself, for example when you close its window. What it writes is in a terminal window, and not on the
serial port. The pictures that it shows are in that window too. If you end the system, it stops these programs first.

The memory of a program isn't limited, unless you start it with `start_with_memory(200, "examples/clock")`, with the number of megabytes. Before a
program starts, the session manager makes sure that at least 64 MB is free. A window's surface takes more memory on a larger screen, so the session manager adds the size
of four surfaces as large as the screen to 48 MB, and uses the result if it is more than 64 MB. On a screen of 3840 by 2160 pixels, that is about 170 MB. If less than
that is free, the session manager ends some analysers or the build server, as described below. The process with the terminal window usually needs 32 MB. For that
one, the session manager adds two such surfaces to 24 MB (`session-manager/terminals.ghul`).

The session manager doesn't reserve memory for the programs that `run`, `start` and `explore` start, or for the compilers, because you can start those again.
It reserves half of what the terminal window of such a program usually needs, and all of it for an editor's window. The session manager keeps 96 MB for itself.

If a program writes a PNG file and then calls ghul-raster's `show` with its name, you see the picture on the screen, below what the program
has written so far. On the serial port you see its size instead. The program doesn't draw the picture itself: it asks the shell, which starts
the program `tools/show` to read the file. To show a PNG file yourself, call the shell's function, as in `show("plot.png")`. If the picture is animated,
you see its first frame.

A program can keep temporary files in `/tmp`, which is empty each time that a program starts. That directory is `system/temporary` on the
disk.

A program runs in a process of its own, separate from the lines that you type, so what it defines is gone when it exits.

`run` uses the compiler process that stays running, so it doesn't wait for the libraries to compile. The result only has the program's own
code. The shell then starts another process from the base program, which has the code of the libraries. Your program is a module, and that
process loads it and runs it (`shell/cells/sessions.ghul`).

The session manager keeps the compiled programs in memory until the system restarts, up to 32 MB of them. After a restart, the first start of
each program compiles it again. If you run a program again from the same shell, or
start it again with `start`, it doesn't have to be compiled. The session manager compares a hash of the
sources, the compiler's arguments, and the last changes to the libraries and the compiler. If any of those is different, it compiles the program again.

The compiler optimizes a program, but not the lines that you type, because compiling a short line would take longer than running it
without optimization. If the compiler process can't compile the program, for example because there isn't enough memory, the shell prints
a message, and compiles it together with the libraries in a new process, which takes much longer.

Anything else is ghūl. The shell compiles it with the compiler in `system/` on the disk, and shows the type and the value of the last
expression. The compiler stays running (`session-manager/compiler.ghul`). It compiles the libraries once, makes a checkpoint, and rolls back to
it after each line. Rolling back takes about 50 ms.

The compiler process uses about 480 MB between lines. While it compiles, the copies of the pages that it changes also count as its memory.
It then needs up to about 900 MB for most programs, and 1.2 GB for a program with 40 types of list. Its memory isn't limited or reserved.

So if programs have used up the memory, the shell might not be able to compile any line, and that includes a call of `stop` or `exit`. You can
still stop a program by pressing Ctrl-C in its window, because that doesn't need the compiler.

The compiler process doesn't read the libraries again for each line. The session manager checks whether a file in the libraries' directories has
changed, and restarts the compiler process if one has.

One process runs all the lines (`shell/cells/sessions.ghul`). Each line is a cell, and the process loads it as a module, so later lines can use the functions, types and
variables that a line defined, including open files and functions in variables. The session library of ghūl's REPL works out what each line
uses from the earlier ones (`shell/session_lines.ghul`), and `shell/module_builds.ghul` writes the compiler's arguments. `ghul` fetches the library and the editor from the
[ghul-cli repository](https://github.com/ghul-lang/ghul-cli) when you build the shell.

If a line throws an exception, the shell shows the message and the functions that it went through. What the line did before the exception
stays, and later lines can use what it defined.

The process makes a checkpoint before each line. It rolls back if the line causes a fault, overflows the stack, runs out of memory,
calls `exit` or takes longer than a minute, or if you press Ctrl-C. The minute includes the time that the line waits for you to type. The
variables then have the values that they had before the line, and later lines can't use what the line defined. Changes that it made to files
on the disk stay.

If a line declares a type again, earlier functions and variables go on using the type as it was. The shell lists those that do.

The commands that start with `:` and the search for names come from the same library, so they are the same as in ghūl's REPL. The shell
doesn't have `:ref`, `:nuget` and `:replay`. When you press Tab or F1, or use `:type`, the shell asks an analyser.

### the analysers

An analyser is a compiler process that stays running and replies to questions about source without compiling it to a program
(`session-manager/analyser.ghul`). It lists the names that fit at a position, describes a name, and reports errors. Its memory
isn't limited, but it collects garbage when its heap reaches 432 MB. It takes about 4 seconds to start.

Each project has an analyser of its own, which only has the files of that project. A project is one of these:

- the lines of one shell
- the source files of a directory with a `ghul-project.json`, which are the same ones as for `run`. A file that is open in an editor also
  belongs to it if `sources` doesn't list that file
- if there isn't a `ghul-project.json`, the `.ghul` files in the directory of the file that you edit, and in the directories below it. If the file has
  fewer errors when it's checked by itself, it is a project of its own. An editor can have several such files open

The session manager has a pool of analysers (`session-manager/pool/pool.ghul`). The maximum depends on the memory: 4 with 16 GB, 2 with 3 GB, and 1 with
2,304 MB. An analyser is either for shells, where each line is a cell with a namespace of its own, or for editors, where the files of a
project share their names. If another project needs an analyser after that, the pool takes the one that was used longest ago, and prefers
one of the right kind. It takes the analyser of a shell, or of a project that is open in an editor, last, and it doesn't take one that is working, or that
somebody used in the last 2 seconds. One of the right kind stays running. The pool only replaces its files, which is faster than a start.
Otherwise it stops, and another one starts. When an analyser gets another project, the pool renames its process. After you close the last
editor of a project, its analyser keeps the project until another one needs it.

The project that lost its analyser gets one again when you next type there or press Tab. Until then, an editor keeps the errors that it had. If
the pool can't give a project an analyser, the editor shows `other projects are using the memory` or
`there isn't enough memory to check this file`, and asks again every second. When a program needs memory that isn't free, the pool stops
analysers until there is enough (`make_room`). With 7 GB or more, the pool also keeps one of each kind running, for the next shell and the next editor.

The first check of a shell's session takes seconds, so a shell asks for it as soon as it has started, after any lines that you enter in that time. The
pool only does that with the shell's own analyser, a spare one, or a new one if there is room, and not with less than 4 GB of memory.

Shells and editors ask through the service `analyser` (`session-manager/answers.ghul`). Each one gets a service handle of its own, and an editor's can only be used
for files in the editor's directory. A request is a line of JSON, which `session-manager/pool/projects.ghul` describes. A request or a reply can be longer than
a message, so it is sent in parts (`shell/questions.ghul`).

The pool reads a project's files from the disk. The text of a file that is open in an editor counts instead of the file on the disk, before you save it
too. After each change, the pool sends only the changed file to the analyser, or all of a shell's lines if the change is in a shell. The reply can leave out errors that the change causes
in other files, so the editor asks for a full check when you stop typing. If two editors have files of one project open, both get the errors.
A program that writes a `.ghul` file can tell the pool with the request `changed`. The pool doesn't notice other changes on the disk until you open another
file of the project.

If an analyser stops while it checks a file, the editor shows `the compiler stopped while it checked this file`, and the pool doesn't check the
same text again. When you change the text, the pool starts another analyser.

### when memory is short

The build server (the compiler process that stays running) and the analysers can end at any time. The session manager starts them again when
they are next needed. They only lose what they have cached (`session-manager/restartable.ghul` and `session-manager/starting.ghul`).
Before it ends any of them, the session manager frees the compiled programs that it keeps.

- If less than an eighth of the memory is left, the session manager asks those that were unused for 20 seconds to end, until a quarter is free.
- If a program asks for memory and doesn't get it, the session manager asks those that were unused for 2 seconds.

The session manager first asks the one that was unused for longest to end, and terminates it if it doesn't end within 5 seconds. If that doesn't free enough, the
program's allocation fails.

### the coding agent

The agent is [ghul-agent](https://github.com/ghul-lang/ghul-agent)'s library in a process of its own (`tools/agent`, `session-manager/agents.ghul`). The shell
reserves 64 MB of memory for it. It only has these handles:

| service | what the agent uses it for |
|---|---|
| `files` | the directory in the call, which is `/` for the agent |
| `console` | its terminal window |
| `proxy` | sending requests to the model, and getting the settings for it from the proxy's service `agent-settings` |
| `analyser` | checking the source and looking up names, in the same way as an editor |
| `runner` | compiling and running the program, and evaluating code that uses its functions |
| `guides` | reading `system/guides`, which has examples of ghūl for the model and the language reference |
| `reference` | reading `system/reference`, which has the source, the README and the examples of ghul-gui and ghul-raster |
| `programs` | reading `examples` |
| `requests` | getting what the user asks for in an editor |

The model can read the directories of `reference` and `programs` in the folder `/reference` (`tools/agent/readable.ghul`). The system compiles every
program with the libraries in `system/reference`, so the source that the model reads is always the version that its program uses. The agent leaves out the font
data.

The agent's file handle is only for its workspace. For each other directory in the call, the session manager gives it one more handle, with the name `read-0`, `read-1` and so on. The file
service doesn't change anything through these. For the agent's process, the workspace is `/`, but the model writes paths as you type them in the shell, such as
`/dev-box/viewer/text.ghul`. The agent finds the directory that a path is in, and uses its handle (`tools/agent/project_files.ghul` does this for the workspace). If one
directory is inside another, the agent uses the handle of the inner one, so the model can change a workspace inside a directory that it can only read.

The agent can't start a process. It asks the service `runner` in the session manager for that (`session-manager/runners.ghul`). The runner can only run the program in the agent's directory, or code from the agent together with that program's source.
The program gets a handle that can only read the directory. It also gets 64 MB of memory, and text input and output. It doesn't get the proxy. The runner
terminates it after 10 seconds. The runner runs one program at a time, because all the agents compile to the same files.

The agent only has the tool `test` if the project has tests when the agent starts. The runner compiles and runs them as the shell's function `test` does, and terminates them after 60 seconds.

For the agent's tool `evaluate`, the runner compiles the program's files with one more file, which has the code in a function with the pragma `@entry`. That function runs
instead of the program's own entry function or top-level statements. The compiler process compiles all of this as one module, as it does for `run`. The code runs with the same limits as the
program, and the runner doesn't keep anything between calls. If the code's value is a picture, the code writes a PNG file in its `/tmp`, and the agent reads the file from the runner in parts,
because it doesn't fit in one message. The agent only sends the picture to the model if the proxy's settings say that the model accepts images.

Evaluated code works on a copy of the workspace (`session-manager/project_copy.ghul`), and its file handle is only for that copy. The runner makes the copy before the code starts, without hidden
files, and records the number of each file's last change. If the code ends, the runner finds the files whose number isn't the same any more, and the new and deleted ones. The agent reads those from the runner,
and makes the changes in the workspace in the same way as an edit. It checks all of them first, and doesn't make any of them if one can't be made, for example because an editor has unsaved changes to
that file. If the workspace has more than 500 files or 8 MB, the runner doesn't make a copy, and the code gets a handle that can only read the workspace.

If the code calls `run(input, arguments)`, the runner first compiles the workspace's program, and keeps it in a directory of its own. The code gets a handle for the service `project-program`, which
runs that program as the agent's tool `run` does, but never in a window, and the program reads the files in the copy. `run` is in the library `shell/libraries/agent`. You can't use it in a line in the shell. When the code ends, the runner
terminates a program that is still running.

A program whose manifest has `"opens": "window"` also gets a handle for the display (`session-manager/window_programs.ghul`), and has a copy of the compiled program in a directory of
its own. The runner asks the display for that handle with the operation `one_window`. A process can only have one window open with it, and the window doesn't get the
keyboard focus when it opens. The display tells the runner when the window opens, and the program then doesn't have a time limit. If the program is still running a second later, the agent
gets the output until then and continues. The runner terminates the program before the same agent runs its program again, and when the agent's process ends.

With the operation `run-in-window`, the program doesn't get a handle for the display. The runner writes the agent's clicks and keys to a file in the program's `/tmp`, and
`Windows.use_display` (`windows/windows.ghul`) gives that file to ghul-gui, which opens a window that isn't on the screen. ghul-gui writes each picture as a PNG file in the same
directory, and a report of what happened. The runner keeps the pictures until the same agent's next call, and the agent reads them in parts, as it does for `evaluate`. The time
limit is the same as for a program without a window.

Before the agent changes a file, it asks the pool whether an editor has unsaved changes to it, and doesn't write the file if there are any. An editor without
unsaved changes loads the file again. After a change, the agent sends `changed` to the pool, so an editor with another file of the project gets the new errors.

What the user asks for in an editor goes through the session manager, because the editor and the agent are separate processes that don't have handles for each other. The
editor sends it to the service `agent` (`session-manager/agent_requests.ghul`, `tools/agent/requests.ghul`). Each editor has a handle of its own there, so the
session manager knows the editor's project. It finds the newest agent with that workspace, or opens one. The agent waits for these requests with the service `requests`, as an editor
does for files to show. If the agent is waiting for a line from the terminal at the time, it gives that up with the terminal's operation `give_up_line`, and the terminal keeps what was typed for the next line (`tools/agent/input.ghul`).

### the session manager

The first process starts the session manager (`session-manager/`), which has all the memory that is left. It starts all the other processes: the shell on
the console, more shells in windows, your programs, the compiler and the analysers. They don't end when a shell ends, except for what that shell is waiting for.

Every shell is a process with a session process of its own for its lines. The session manager gives it the service `session-manager`
(`session-manager/operations.ghul`), with operations that start, stop and roll back a process, and compile a program. `shell/remote.ghul` calls them. When a shell
exits, its connection closes, and the session manager terminates the processes that it started for that shell.

The session manager also handles `start`, `started`, `stop`, `edit`, `explore`, `remote`, `agent` and `shell`, because the programs that they open
belong to all the shells (`session-manager/shared_calls.ghul`). A shell sends its current directory and its search path with the call, and shows the text that the
session manager returns.

When you type `exit()` in the shell on the console, that shell asks the session manager to end the system. If an editor is still open, the session manager refuses and returns the
reason. Otherwise it stops your programs, and the machine stops.

If the shell on the console crashes, the session manager writes the reason and starts it again (`session-manager/main.ghul`). You lose your variables, but your programs and
editors stay open. After three crashes in a minute, it waits until you press Enter if any programs are open. If not, the machine stops.

If the session manager itself crashes, the kernel ends everything that it started. The first process then starts it again. After three failures in a minute,
it gives up. This is set in the file `start` on the disk: its first line is the program's path, and the second is `restart`.

### more than one shell

`shell()` starts the program `shell` again, in a terminal window (`session-manager/shells.ghul`). The shells don't share variables, a current directory or a search
path.

All the shells use the same compiler process for lines and programs, and the session manager keeps a queue of requests for it. The compiler can only use files in `system`, so each shell writes its lines there in a directory of its own, such as `system/started/2`.

The session manager reserves about 128 MB of memory for a shell in a window: 64 MB for the shell, 32 MB for its session, and 32 MB for the window, or more on
a large screen. The shell and its session can use more if there is enough. If there isn't enough to reserve, `shell()` shows a message. The three
processes use about 50 MB when the shell opens. All the shells use the same two compilers, so those don't need more memory.

If you resize a window while you are typing in it, the lines wrap in other places. The shell works out where the text that you are typing starts, so
that the editor draws it in the right place (`shell/drawn.ghul`).

## exceptions and faults

When an exception isn't caught, the report has a stack trace:

```text
kernel panic: an exception wasn't caught
  Exception(message = no, inner_exception = null)
  thrown at image+0x69ee  Probe.risky
  called from image+0x5e60  Probe.tidy
  called from image+0x2f73  kernel_main
```

`run.sh` adds the names. To unwind the stack and find exception handlers, the kernel uses the unwind tables that the compiler writes for each
function (`common/unwinder.ghul`). It reports CPU faults in the same way.

## the log

If the computer has free memory at address 8 GB, the kernel keeps a log there, in a ring buffer of 1 MB (`src/kernel_text.ghul`). The log has the
kernel's own text, and what processes write to the serial port, which includes the text on the console. A PC usually keeps what is in its memory when
it restarts. So when the kernel starts, it checks whether that memory has the log of the previous start, and copies that to the next 1 MB before it
starts a new one.

To read a log, a process needs the handle `log` (`program/kernel_log.ghul`). The init process gives it to the session manager only, which reads the
log for the shell's functions `system_log()` and `previous_system_log()`. Other programs, including those that the coding agent runs, don't get it,
because the log can have text that other programs wrote. A log has a checksum, so that the reader can tell whether the memory changed after the kernel
wrote it.

`kept-log.sh` explains how to read the log from Linux.

## building

`tools.sh` finds the compiler, ghul-llvm, ghul-link and ghul-runtime, and lists the variables that you can set to use other versions of
them. It uses `../ghul-runtime` if that is an unchanged checkout of the release that it names, and `../ghul-link` if you have built it.
Otherwise it downloads the releases that it names to `out/fetched`.

The scripts keep most of what they build in `out/kept`, under a hash of the sources, options and tools, because many tests use the same kernel
and services. You can delete that folder at any time.

A new program needs a folder with a `ghul-project.json`. In folders that hold many programs, such as `tests/programs/`, the manifest above
them has what they share. `projects.sh` checks that every project compiles, and that every source file is in one. `test.sh` runs it too.

An editor and `projects.sh` can accept a program that a build refuses:

- The root project always includes `format/` and `connection/`, but a build only includes them if you set `RTTI=1`, so that programs that don't
  use them are smaller. If a program uses them and you build it without `RTTI=1`, it doesn't compile.
- Some sources are listed in scripts. `test.sh` lists those of ghul-link, which is in another repository, and builds some of `tests/works/` a
  second time as programs. `compiler/tree.sh` and `shell/system.sh` list what the compiler is given on the system, which doesn't have a `ghul`
  command to read a manifest.

With `RACE_DELAY=100` a processor waits for a random time of up to 100 microseconds before it halts. It also does this before and
after it clears or copies memory without the kernel lock (`processor_delay` in `machine/x86-64/interrupts.s`). Another processor or an interrupt is then more likely to come in between, so a
race condition there shows up as a test that fails or hangs.

With `COLLECT_EVERY=1` the collector also overwrites the memory that it frees, so a reference that it missed shows up as a wrong answer.
`tests/works/collected` allocates 1 GB, and then takes longer than the time a test is given.
