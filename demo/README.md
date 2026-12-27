# recording a demo video

`record.sh` runs the system in QEMU, types and moves the mouse as a scenario says, and records each frame. The video is
the same if the computer is slow or busy. The comment at the start of each script explains its arguments.

| file | what it is |
| --- | --- |
| `record.sh` | records a video, or measures how long each wait takes on this computer |
| `scenario` | what the demo types, and how long it waits |
| `files/` | files that the demo reads, to copy to the machine's disk first |
| `qemu.patch` | lets QEMU run as many instructions in a nanosecond as a current PC does |
| `share.sh` | makes H.264 and AV1 videos from a recording, for web pages |
| `cut.sh` | makes a short video from parts of longer ones |
| `short` | the list of parts for the short demo, with its captions |
| `teaser` | the list of parts for a teaser of about 20 seconds |
| `lines.svg` | the card with the line counts, which the short demo shows |

You need `ffmpeg`, ImageMagick, and a QEMU that you built with `qemu.patch`. The start of the
patch file has the commands to build it. A recording of four minutes takes about 40 minutes.

## recording the demo

Unpack a release. Then make copies of its disk and a disk for `saved`:

```sh
mkdir recording
cp ghul-os/shell.img recording/disk.img
files/image.sh recording/disk.img put notes.txt demo/files/notes.txt
files/image.sh recording/saved.img make 4096
```

First measure the waits on this computer, then record. Make new copies of both disks before each run, because the demo writes to them.

```sh
export MEMORY=4096 OUT=ghul-os DISK=recording/disk.img DISK2=recording/saved.img
KVM=1 demo/record.sh demo/scenario recording/measured.mkv
RATE=7 QEMU=<your QEMU> demo/record.sh demo/scenario recording/first.mkv
RATE=7 QEMU=<your QEMU> REAL=recording/measured.waits COUNTED=recording/first.waits \
    demo/record.sh demo/scenario recording/demo.mkv
demo/share.sh recording/demo.mkv recording/demo
```

If you change the scenario, the lines of its waits can move, so measure them again.

The machine in the demo has 4 GB of memory. With 3 GB, the editor doesn't have enough memory to check the file while the other
programs are open.

The video stops for a few seconds while the machine boots, so that you can read the boot messages. To record without the stop, set
`HOLD=0`.

With `SEED`, you choose a different set of times between keys and paths of the pointer. It is a number. The same number always gives the same video.

## making the short videos

`short` and `teaser` list parts of the recording. `short` also uses two videos of VS Code, one with the source of the kernel and one
with the source of the compiler. Those two aren't in this repository, so record your own or remove their lines. The frame
numbers belong to one recording of ghūl OS 0.21.0. If you record the demo again, change them too.

The card with the line counts uses Fira Sans and Fira Code, so install those fonts first.

```sh
demo/cut.sh demo/short recording/short
demo/share.sh recording/short.mp4 recording/ghul-os
demo/cut.sh demo/teaser recording/teaser
```

`recording/short.vtt` has the captions, which are the `caption` lines of `short`. Add it to a web page as the video's subtitles.
