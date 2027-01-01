# ghul-os for a real PC

This is a build of [ghul-os](https://github.com/ghul-lang/ghul-os), a small operating system for x86-64 PCs, with its shell, the ghūl
compiler and about 300 Rosetta Code programs. You start it from a USB stick, and it can keep your files there. It
isn't designed to read or write the PC's own disks.

**This is an experimental operating system, provided without warranty of any kind (see [the license](licenses/ghul-os)). If you run it on
your own hardware, you do so entirely at your own risk: it could destroy your files, or damage the computer permanently so that it no
longer starts (brick it). If you aren't sure, don't run it on a real computer; run it in a virtual machine instead.**

You need:

- a PC with an x86-64 processor, UEFI firmware and at least 4 GB of memory
- a keyboard and a mouse, which can be USB ones. You can use the prompt without a mouse
- a USB stick with a FAT32 file system and 200 MB free

To start the system:

1. Copy the `EFI` folder and the file `ghul-os.files` to the top folder of the USB stick. If the stick already has a file `EFI/BOOT/BOOTX64.EFI`, the PC uses it to start something else,
   so use another stick.
2. Turn off Secure Boot in the PC's firmware settings, because the kernel isn't signed.
3. Restart the PC and choose the USB stick from its boot menu. On many PCs, you press F12, F11 or Esc to open the menu.
   If the menu lists the stick twice, choose the entry that starts with `UEFI:`. The other one doesn't start the system.

Then type ghūl at the prompt. `:help` lists the commands, and `version()` shows the version of the system.

To stop the system, type `exit()`. The PC restarts a minute later, or you can turn it off.

The system runs programs on all of the PC's processors. If you want it to use only one, get
[the source](https://github.com/ghul-lang/ghul-os) and set `SMP=off` for `release/pc.sh`, which builds this archive.

## things to try

```ghul
run("rosetta/barnsley-fern")
start("clock")
start("pendulums")
explore()
edit("examples/clock/face.ghul")
shell()
monitor()
```

- `run` compiles a program and runs it. This one shows a picture.
- `start` does the same, but you can type at the prompt again while the program runs. If the program writes text or shows pictures, they are in a
  terminal window.
- `explore` opens a window with a list of the files. To run a program, select it and click Run. To open a text file in the editor, double-click it
  or click Edit.
- `edit` opens a text editor, which underlines errors in ghūl source. Ctrl-Space completes a name, Ctrl-S saves the file and Ctrl-Q closes the
  editor.
- `shell` opens another shell in a window, with its own variables. To close it, type `exit()` there.
- `monitor` opens a window with graphs of the CPU and memory use. Press Tab for a list of the processes. `processes()` shows that list at the prompt.

`examples/` also has `logo` and `order`. `cd("rosetta")` changes the current directory, and `cd()` goes back to the top one. If a
program isn't in the current directory, `run` and `start` look for it in `saved` and `examples`.

You can move a window by its title bar, and resize most windows by dragging the right or the bottom border. To maximize a
window or restore it, click the square button in its title bar or press Alt-F10. To minimize it, click the button with
the line or press Alt-F9. To restore it then, click its name in the dock at the bottom of the screen. To
minimize all windows, click `console` in the dock or press Ctrl-Alt-D, and do that again to bring them back. Ctrl-+ and Ctrl-- make the text in the
console or a terminal window larger or smaller, and Ctrl-0 sets it back. To type at the prompt again, click the console or press Ctrl-Alt-F1.

[The repository's README](https://github.com/ghul-lang/ghul-os#at-the-prompt) says more about each of these.

## if the screen stays black

On a PC with Intel HD Graphics 6000, the system changes the size of the screen to 3840 by 2160 or 1920 by 1080 pixels if the monitor lists that size. If you
don't see a picture after that, restart the PC. When you see `press Escape in the next 3 seconds`, press Escape. The screen then keeps its first size, but
only until the next restart.

## keeping your files

Leave the stick in the PC, and save what you want to keep in the folder `saved`:

```ghul
IO.File.write_all_text("saved/notes.txt", "remember this")
```

Everything else is in memory, so you lose it when the system stops. The files in `saved` are inside `ghul-os.files` on the stick. That file
has room for 64 MB. The system doesn't write to any other part of the stick.

- Before you pull out the stick or turn off the PC, type `exit()`, or wait a few seconds after you last saved something.
- If you pull out the stick while the system is running, plug it in again to use `saved` again. You lose any change that wasn't saved yet.
- To move to a newer version of the system, only copy its `EFI` folder. If you also copy `ghul-os.files`, you replace your files with an empty folder.
- To make a backup, copy `ghul-os.files` to another computer.

If the folder `saved` isn't there, look at the lines that start with `usb:` above the first prompt. They show whether the system found the stick and
the file.

## if the mouse wheel scrolls the wrong way

Some trackpads and mice scroll in the opposite direction to the one that you expect. To invert the wheel of one device:

1. Look at the lines that start with `usb:` above the first prompt, and find the one for your mouse, such as `usb: port 2: 1234:abcd is a mouse`. `1234:abcd`
   is the device's vendor and product. If a keyboard and a trackpad share a receiver, the line says `is a keyboard and a mouse`.
2. Put a text file called `ghul-os.settings` in the top folder of the USB stick, with your own device in place of this one:

   ```
   invert-wheel 1234:abcd
   ```

   To invert more than one device, add a line for each.
3. Restart the PC. The system then shows a line that ends with `the wheel of 1234:abcd is inverted`.

Other mice aren't affected.

## if the clock shows the wrong hour

The system takes the PC's clock to be in UTC, and shows that time until you set your time zone's offset:

1. Put this line in `ghul-os.settings` in the top folder of the USB stick, with your own offset from UTC in hours and minutes. Use `-` if your time is behind UTC:

   ```
   time-offset +1:00
   ```

   If the file doesn't exist, create it as a text file.
2. Restart the PC. The system then shows a line that ends with `local time is +1:00 from UTC`.

The system doesn't adjust for daylight saving time, so change the line when your clocks change.

## sending requests to an HTTP service

You can send a request from the prompt to an HTTP service, such as a language model (LLM), and the proxy streams the reply back. ghul-os doesn't have TCP, so
[the proxy](https://github.com/ghul-lang/ghul-os/tree/main/proxy#readme), a program on a Linux computer on your local network, passes the request on to the service.

The PC needs an Intel I211 network card. Wi-Fi doesn't work, and most other cards don't.

1. Build the proxy on the Linux computer. In [its settings file](https://github.com/ghul-lang/ghul-os/tree/main/proxy#settings), set `listen` to that computer's address and port, and `allow` to the address that the PC will have.
2. Put a text file called `ghul-os.network` in the top folder of the USB stick, with your own addresses in place of these:

   ```
   address 192.0.2.10/24
   proxy 192.0.2.2:4680
   ```

   `address` is the PC's address and prefix length. Choose an address on your local network that other devices don't use, because the system doesn't get one from
   your router. `proxy` is the Linux computer's address and the port that the proxy listens on. If that computer isn't on the same local network, add a line
   with your router's address, such as `gateway 192.0.2.1`.
3. Connect the network cable, and start the PC.

Then try the proxy's own service, `echo`, which slowly sends back what you send:

```ghul
Proxies.ask("echo", "the proxy sends this back in parts")
```

If the system can't use the network, the line that starts with `first: programs can't use the network` above the first prompt shows why. The
packets between the PC and the proxy aren't encrypted, so anyone who can read your local network's traffic can read them.

## the coding agent

`agent("examples/clock")` opens a coding agent in a window, which can change the program in that directory. It uses an LLM on another computer, through the
proxy. [The repository's README](https://github.com/ghul-lang/ghul-os#the-coding-agent) describes how to set that up.

## what it has been tried on

It has only been tried on one PC, so it might not start on yours, or might not find your keyboard.
