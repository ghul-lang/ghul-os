# ghul-os

This is a build of [ghul-os](https://github.com/ghul-lang/ghul-os), a small operating system for x86-64 PCs, with its shell, the ghūl
compiler and about 1,700 Rosetta Code programs. You run it in QEMU, on Linux. On Debian or Ubuntu, install QEMU and the UEFI firmware:

```sh
sudo apt-get install ovmf qemu-system-gui qemu-system-x86
```

Then run `./start.sh`, and type ghūl at the prompt, in the window or in the terminal. The window can show pictures: try
`run("rosetta/barnsley-fern")`. `:help` lists the commands, and `exit()` shuts the system down. The comments at the top of
`start.sh` list its options. The repository's README has more to try.

The firmware clears the terminal when the system starts. If there were messages before that, `start.sh` shows them again when the system stops.

`esp/EFI/BOOT/BOOTX64.EFI` is the kernel, and `shell.img` is the disk. What you save stays on the disk.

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

Click in the viewer to use the mouse in the system, and press Shift-F12 to release it.

QEMU only accepts connections from the computer that it runs on, so you need the tunnel. It doesn't ask for a password, so anyone else who
is logged in to that computer can connect too. To use another port, set `SPICE_PORT`.

## licenses

ghul-os, the ghūl runtime library, ghul-raster, ghul-cli's libraries, ghul-edit and ghul-gui are under the MIT license, in `licenses/ghul-os`. These
parts have their own:

- the ghūl compiler, on the disk, is under the GNU Affero General Public License, in `licenses/ghul`. It is version COMPILER_VERSION, and its source is
  [ghul-lang/ghul](https://github.com/ghul-lang/ghul/tree/vCOMPILER_VERSION)
- the Fira Code fonts, in the kernel and in ghul-raster on the disk, are under the SIL Open Font License, in `licenses/fonts`
- the Rosetta Code programs are under the MIT license too, with their own copyright notice, in `licenses/rosetta`
