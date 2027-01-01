# recording the screen

ghul-os can record its screen and send the recording over the network to a Linux computer, where the receiver saves it. The recording has exactly the
pixels that ghul-os drew. ghul-os encodes and sends only the parts of the screen that change.

**The stream isn't encrypted.** Anyone who can read packets on your network can see what is on the screen while you record. Use a network that you trust.

Build the receiver, and start it with the address and port where it listens, and the file for the recording:

```sh
screen-stream/receiver/build.sh
out/screen-receiver/ghul-os-screen-receiver receive 192.0.2.2:4682 tour
```

Add the same address and port to ghul-os's network settings, and start ghul-os again:

```
screen-receiver 192.0.2.2:4682
```

In QEMU, the receiver's address is 10.0.2.2, and the receiver can listen at 127.0.0.1. `SERVICES` has to include `network` and `recorder` when you build
the kernel.

Then start and stop the recording in ghul-os's shell:

```ghul
start_recording()
stop_recording()
```

`stop_recording()` writes how many frames were sent. Stop the receiver with Ctrl-C after that.

## making a video

ghul-os only sends a frame when something changes, so the time between frames varies. `video.sh` makes a video with a constant frame rate, and needs
ffmpeg:

```sh
screen-stream/receiver/video.sh tour tour.mkv
screen-stream/receiver/video.sh tour tour.mp4 -c:v libx264 -crf 18 -pix_fmt yuv420p
```

The first command keeps each pixel's color, but some players can't show that format. The second passes other options to ffmpeg. `RATE` sets the number
of frames per second, which is 30 by default.

The receiver has more commands for a recording:

| command | what it does |
|---|---|
| `about <file>` | writes the size of the picture, and how many frames there are and how many are missing |
| `picture <file> <frame> <picture>` | writes one frame as a PPM file. Frame 0 is the last one |
| `find <file> <picture>` | finds the frame that is the same as a PPM file, such as a screenshot from QEMU |

## how it works

The recorder (`services/recorder`) is a process. It starts with the system if the settings have a `screen-receiver`, and waits until you start a
recording. Only the session manager has a handle for it, so the programs that you run can't record the screen.

- **The display service draws the changed areas again in a framebuffer that it shares with the recorder,** after the page flip. It only does that while
  the recorder waits for a frame. If it draws more often than that, the next frame has all the changes.
- **The recorder compares 32x14 tiles with its own copy of the last frame,** and encodes those that are different. The encoding is lossless: it uses
  run lengths, the row above, and a cache of 64 colors.
- **Packets are UDP datagrams of up to 1,472 bytes.** Each has the number of its frame. The receiver asks for lost packets again, and the
  recorder keeps the last 8 MB for that.
- **The pointer isn't part of the picture if the graphics card draws it.** Each frame has the pointer's position, and the receiver draws it in a video.
