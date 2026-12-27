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
| `teaser` | the list of parts for the short video |

You need `ffmpeg`, ImageMagick, and a QEMU that you built with `qemu.patch`. The start of the
patch file has the commands to build it. A recording of four minutes takes about half an hour.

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

`SEED` is a number that chooses the times between keys and the paths of the pointer. The same number always gives the same video.

`recording/demo.vtt` has the captions, which are the `caption` lines of the scenario. Add it to a web page as the video's subtitles.

## making the short video

`teaser` uses three videos: the recording, one of VS Code and one of the playground. The last two aren't in this repository.
Change the `video` lines to where your videos are. The frame numbers belong to one recording, so change those too.

```sh
demo/cut.sh demo/teaser recording/teaser
```
