# ghul-os

A small operating system in ghūl, for interest. So far it boots on x86-64 under UEFI, takes the
machine over from the firmware, prints `hello from ghūl` on the first serial port and stops.

```sh
./test.sh          # build, boot in QEMU, check the output
./build.sh         # build out/esp/EFI/BOOT/BOOTX64.EFI
./run.sh           # boot what was built; KVM=1 uses the processor directly
./probes.sh        # which language features work with nothing under them
```

It needs a native ghūl compiler, ghul-llvm, a ghul-runtime checkout, GNU binutils, QEMU and OVMF.
`build.sh` lists the variables that name them.

## layout

- `src/`: the kernel, in ghūl. `machine.ghul` declares what it needs from the machine.
- `machine/x86-64/`: startup, port input and output, and the linker script, in assembly.
  - `runtime.s` stands in for libghul.
  - `no_heap.s` lets a kernel that allocates link, and stops it when it does.
- `probes/`: one language feature each.

There is no C.
