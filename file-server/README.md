# the file server

The file server is a Linux program that lets ghul-os use the files in one directory on your computer. In ghul-os, the directory is `/dev-box`. You can
edit the files there, and compile and run programs from it.

The server doesn't implement NFS or SMB. It uses the same small protocol over UDP as [the proxy](../proxy/README.md), because ghul-os doesn't have TCP.

```sh
file-server/build.sh
out/file-server/ghul-os-file-server --make-key ~/.config/ghul-os-file-server.key
out/file-server/ghul-os-file-server settings.txt
```

`--make-key` writes a new random key to a file that only you can read. The settings say which directory to serve, and where the key is:

```
directory /home/me/src/my-project
key /home/me/.config/ghul-os-file-server.key
```

| setting | what it does |
|---|---|
| `directory <path>` | sets the directory to serve |
| `key <file>` | names the file with the key. The file can't be in the directory that you serve, and the server refuses to start if other users can read it |
| `listen <address>:<port>` | sets where the server listens. The default is `127.0.0.1:4681`, which ghul-os can reach from QEMU |
| `allow <address>` | adds a computer that the server answers. If you don't add any, that is only 127.0.0.1 |

Then add two lines to ghul-os's network settings, with the server's address and the 64 digits from the key file:

```
file-server 10.0.2.2:4681
file-server-key <the key>
```

In QEMU, the settings are in the file `network` on the disk, and `SERVICES` has to include `network` and `mount` when you build the kernel.

## using the files

```ghul
list("/dev-box")
edit("/dev-box/hello.ghul")
run("/dev-box/hello.ghul")
```

- **ghul-os keeps what it reads in memory,** and doesn't notice when you change a file on your computer. Call `remount()` to read the files again.
- **If a file has changed on your computer since ghul-os read it, saving it from ghul-os fails,** and doesn't overwrite it. Your text is still in the editor.
  To keep it, call `remount()`, and save again: the editor asks whether to save over the other version. To use the other version instead, call
  `remount()`, quit the editor without saving, and open the file again.
- **The server replaces a file in one step.** If the server stops in the middle of a save, the file has either the old text or the new text.
- **If the server doesn't respond, reading or saving a file fails after about 3 seconds.** You can use the files again within a few seconds of the server coming back.
- **A file that you save can have up to 4 MB.** The server is meant for source code.

The server prints a line for each change that it makes.

## what it protects

- **The server only uses files in the directory that you name.** It refuses paths with `..`, and doesn't follow symbolic links that lead out of the directory.
- **The server doesn't serve names that start with a dot,** such as `.git`. You can't list, read or write them from ghul-os.
- **Every packet has an authentication code** (HMAC-SHA-256) that is made with the key. The server ignores packets with a wrong code, and doesn't
  accept replayed requests.
- **The server runs as you,** so it can change any file in the directory that you can change.

**The packets aren't encrypted.** Anyone who can read your local network's traffic can read the files that you use. In QEMU, the packets don't leave your
computer.

Any program that can read the file `network` on ghul-os's disk can read the key. If the disk is in the kernel's image, the settings are on the USB stick
instead, and only the first process reads them.
