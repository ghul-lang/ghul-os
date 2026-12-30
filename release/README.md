# ghul-os

This is a build of [ghul-os](https://github.com/ghul-lang/ghul-os), a small operating system for x86-64 PCs, with its shell, the ghūl
compiler and about 1,700 Rosetta Code programs. You run it in QEMU, on Linux. On Debian or Ubuntu, install QEMU and the UEFI firmware:

```sh
sudo apt-get install ovmf qemu-system-gui qemu-system-x86
```

Then run `./start.sh`, and type ghūl at the prompt, in the window or in the terminal. `:help` lists the commands, and `exit()` shuts the system
down. The comments at the top of `start.sh` list its options.

While your pointer is over the window, the system's pointer follows it. If your desktop uses X11, keys such as Alt-F4 and Alt-Tab are then for the
system too.

If your desktop uses Wayland, press Ctrl-Alt-G to use those keys in the system, and press it again to use them on your desktop. The first time,
GNOME asks whether to allow that. The close button of QEMU's window doesn't work with Wayland, so that Alt-F4 can't stop the system. To shut
the system down, type `exit()`, or choose Quit in QEMU's Machine menu.

The virtual machine has half as much memory as your computer, but at least 3 GB and at most 6 GB. To choose the amount yourself, in megabytes, start
it with `MEMORY=4096 ./start.sh`.

It has one processor. To give it four, start it with `PROCESSORS=4 ./start.sh`. Several programs can then run at the same time. For a computer
with 4 cores and 8 hardware threads, you can use `PROCESSORS=8,cores=4,threads=2`. Don't give it more than your computer has.

The system's screen is 1280 by 800 pixels. To make it larger, set `SIZE`, as in `SIZE=1920x1080 ./start.sh`. The width can be 1280 to 3840, and the height 720 to 2160.

The firmware clears the terminal when the system starts. If there were messages before that, `start.sh` shows them again when the system stops.

`esp/EFI/BOOT/BOOTX64.EFI` is the kernel, and `shell.img` is the disk. What you save stays on the disk.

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
minimize all windows, click `Console` in the dock or press Ctrl-Alt-D, and do that again to bring them back. Ctrl-+ and Ctrl-- make the text in the
console or a terminal window larger or smaller, and Ctrl-0 sets it back. To type at the prompt again, click the console or press Ctrl-Alt-F1.

[The repository's README](https://github.com/ghul-lang/ghul-os#at-the-prompt) says more about each of these.

## viewing the screen from another computer

If ghul-os runs on a computer that you use over ssh, you can view its screen with SPICE. On that computer, install QEMU's SPICE support and start
the system with it:

```sh
sudo apt-get install qemu-system-modules-spice
SCREEN=spice ./start.sh
```

On the computer in front of you, install the viewer and open an ssh tunnel, with your own user name and the name of the other computer. Then
start the viewer:

```sh
sudo apt-get install virt-viewer
ssh -fN -L 5930:localhost:5930 user@host
remote-viewer spice://localhost:5930
```

While your pointer is over the viewer, the system's pointer follows it.

QEMU only accepts connections from the computer that it runs on, so you need the tunnel. It doesn't ask for a password, so anyone else who
is logged in to that computer can connect too. To use another port, set `SPICE_PORT`.

## licenses

ghul-os, the ghūl runtime library, ghul-raster, ghul-cli's libraries, ghul-edit and ghul-gui are under the MIT license, in `licenses/ghul-os`. These
parts have their own:

- the ghūl compiler, on the disk, is under the GNU Affero General Public License, in `licenses/ghul`. It is version COMPILER_VERSION, and its source is
  [ghul-lang/ghul](https://github.com/ghul-lang/ghul/tree/vCOMPILER_VERSION)
- the Fira Code fonts, in the kernel and in ghul-raster on the disk, are under the SIL Open Font License, in `licenses/fonts`
- the Rosetta Code programs are under the MIT license too, with their own copyright notice, in `licenses/rosetta`
