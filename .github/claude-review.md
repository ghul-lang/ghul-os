# Cloud code review brief

What this repository is, and what to watch for in it. Everything else - what PR
context is available, how to post a review, what makes a finding worth raising,
comment hygiene, PR-description shape - comes from the review workflow's runtime
notes. Don't restate it here: this file is read first, so a stale copy would
silently override the current text.

## What this repo is

`ghul-os` is a small operating system for x86-64, written in ghūl and some
assembly. There is no C. It isn't a library or a package, so it doesn't have a
version or releases.

- `src/` is the kernel, and `machine/x86-64/` what it needs of the processor.
- `program/` is linked into every program. `common/` is in the kernel and in
  programs.
- `services/` are the drivers and the file service, which are programs.
- `connection/` and `format/` are how programs call each other with ghūl values.
- `shell/` and `compiler/` run lines of ghūl on the system itself.

## What to watch for here

- **The kernel trusts nothing from a program.** Every address, length, count and
  handle in a system call is checked before it is used, sums that could overflow
  included. A program that gets one wrong is refused or stopped, and the kernel
  carries on.
- **Nor does a service.** What a caller sends is data that can be wrong in any way.
- **Every resource belongs to someone.** Memory, handles, calls in flight and assigned
  devices all go back when a program ends, however it ends.
- **What an interrupt or the collector reaches doesn't allocate or throw.** The
  names of those functions are in `NO_ALLOCATE` in `build.sh` and `tools.sh`, and
  a new one has to be added there.
- **Files survive losing power at any moment.** Nothing in use is overwritten, and
  a new header is written last (`files/FORMAT.md`). A change to the format
  changes its version.
- **Each `ghul-project.json` stays right.** The scripts build from it, and it is
  what an editor reads.
- **A test doesn't depend on timing.** The machines that run them can be slow.
- **The README and `docs/how-it-works.md` stay true.**
