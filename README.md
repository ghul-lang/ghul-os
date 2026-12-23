# ghul-os

A small operating system in ghūl, for interest. So far it boots on x86-64 under UEFI, takes the
machine over from the firmware, maps memory with page tables of its own, takes timer interrupts,
and runs ordinary ghūl with ghūl's own garbage collector. It has an unwinder of
its own for exceptions. When something goes wrong it says what and where on the first serial
port, and stops.

```sh
./test.sh          # build and boot the kernel once for each test
./build.sh         # build out/esp/EFI/BOOT/BOOTX64.EFI
./run.sh           # boot what was built; KVM=1 uses the processor directly
COLLECT_EVERY=1 ./test.sh   # the same tests, collecting at every allocation, which is slow
./probes.sh        # try the features the kernel doesn't have yet
```

It needs a native ghūl compiler, ghul-llvm, a ghul-runtime checkout, GNU binutils, QEMU and OVMF.
`tools.sh` finds the first three, and has the variables that name them.

## layout

- `src/`: the kernel, in ghūl. `machine.ghul` declares what it needs from the machine.
- `machine/x86-64/`: what it needs, in ghūl and assembly. `runtime.s` stands in for libghul.
- `tests/works/`: features of ghūl that work in the kernel.
- `tests/stops/`: faults, and what the kernel says about each.
- `probes/`: features that don't work yet.

With `COLLECT_EVERY=1` the collector also overwrites what it frees, so a reference it missed
shows up as a wrong answer. `works/collected` allocates 1 GB, and then takes longer than a
test is given.

There is no C.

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
