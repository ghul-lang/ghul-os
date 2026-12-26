# ghul-os for a real PC

This is a build of [ghul-os](https://github.com/ghul-lang/ghul-os), a small operating system for x86-64 PCs, with its shell, the ghūl
compiler and about 300 Rosetta Code programs. You start it from a USB stick. It doesn't read or write the PC's own disks.

You need:

- a PC with an x86-64 processor, UEFI firmware and at least 4 GB of memory
- a keyboard, which can be a USB one
- a USB stick with a FAT32 file system and 100 MB free

To start the system:

1. Copy the `EFI` folder to the top folder of the USB stick. If the stick already has a file `EFI/BOOT/BOOTX64.EFI`, the PC uses it to start something else,
   so use another stick.
2. Turn off Secure Boot in the PC's firmware settings, because the kernel isn't signed.
3. Restart the PC and choose the USB stick from its boot menu. On many PCs, you press F12, F11 or Esc to open the menu.

Then type ghūl at the prompt. `:help` lists the commands. Try `run("rosetta/barnsley-fern")`, which shows a picture.

Everything is in memory, so what you save is lost when the system stops. To stop it, type `exit()`. The PC restarts a minute later, or you can turn
it off. The system doesn't support networking, and it uses one processor core.

It has only been tried on one PC, so it might not start on yours, or might not find your keyboard.
