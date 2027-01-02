# remote programs

A program that runs on a Linux computer, such as a web browser, can have a window in ghul-os. ghul-os shows the program's picture, and sends the
program your keys, the pointer and the clipboard. A server on the Linux computer runs the program, and it runs only the programs in its settings.

Everything is encrypted, with a key that both computers have.

**The server isn't in this repository yet.** Until it is, `remote` doesn't have anything to connect to. This directory has the protocol and
ghul-os's side of it.

## setting it up

With a server running on the Linux computer, add two lines to ghul-os's network settings, with the server's address and its key, which is 64 hexadecimal
digits. Then start ghul-os again:

```
remote-server 192.0.2.2:4684
remote-server-key <the key>
```

In QEMU, the server's address is 10.0.2.2, and the settings are in the file `network` on the disk.

### several servers

You can have more than one server, such as one that runs browsers under an account of their own, and one that runs everything else under yours. Put
each key below its server:

```
remote-server 192.0.2.2:4684
remote-server-key <the first key>
remote-server 192.0.2.2:4685
remote-server-key <the second key>
```

ghul-os asks the servers in this order, and a program runs on the first server that has it. If a server doesn't answer, ghul-os waits for it and
doesn't ask the next one, so a browser can't run under your own account because its server is down.

## opening a program

Use the name that the program has in the server's settings:

```ghul
remote("browser")
```

To set how large the program draws its text and everything else, add a percentage from 50 to 400. Without it, the scale is 100, or 167 on a screen that
is at least 2560 pixels wide:

```ghul
remote("browser", 125)
```

A program that is already running keeps its scale.

- **The window is like any other:** you can move it, resize it, minimize it and put it in a tile. The program draws at the window's size.
- **Closing the window asks the program to close.** If the program asks you something first, such as whether to save, you can answer. Close the window
  again to leave the program without an answer.
- **If the connection fails,** the window stays, and connects again when the server responds. The program keeps running on the server.
- **The clipboard is shared while the window has the keyboard.** The program gets the text that you copied in ghul-os when you click its window, so don't
  open a program that you don't trust with that.
- **Each program has one window for now.** Another window that the program opens is part of the same picture.
- There isn't any sound.

## how it works

The viewer (`viewer/`) is a process for each window. It runs the session with the server, and decodes the picture into the window's surface.

- **Only the viewer can use the network.** The session manager passes it handles for the network service and for the servers' addresses and keys. The
  first process reads those from the settings. The programs that you run don't get either handle.
- **The handshake is `Noise_NNpsk0_25519_ChaChaPoly_SHA256`,** from the Noise Protocol Framework. Each session has new keys, so somebody who gets the
  shared key later can't decrypt what they recorded. The packets are encrypted with ChaCha20-Poly1305.
- **The picture is exact.** It is divided into tiles of 32 by 16 pixels, and the server sends the ones that change. If part of the picture has moved, as
  it does when you scroll, the server sends the move instead.
- **The frame rate adapts.** The viewer acknowledges what it has decoded, and the server sends the next frame after that. If the network or the
  processor is slow, the server sends fewer frames, with a maximum of 30 a second.
- **Keys, buttons and the clipboard arrive once and in order,** with sequence numbers and retransmission. For the pointer's position, only the newest counts.
- **The viewer checks the server's data.** It ends the session if a message would draw outside the picture.
