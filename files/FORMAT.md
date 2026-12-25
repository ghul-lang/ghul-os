# the format of files on a disk

This is version 1 of the format. `volume.ghul` reads and writes it.

A disk is a series of numbered blocks of 4096 bytes each. A number is stored with its lowest byte first.

**A block that is in use is never overwritten.** Changes are written to free blocks. Writing a new header
then makes all of them take effect at once. If the power goes off before that, the disk still has
everything as it was before the changes. So the format doesn't need a journal, and you never have to repair
a disk after a power failure.

## the header

Blocks 0 and 1 each have a header. The current one is the one with the higher generation. If its checksum is
wrong, the other one is used. Each new header is written over the older one.

| offset | length in bytes | contents |
|---|---|---|
| 0 | 8 | `ghulfile` |
| 8 | 4 | the version of the format that wrote it |
| 12 | 4 | the oldest version that can read this disk |
| 16 | 4 | the oldest version that can write to this disk |
| 20 | 4 | how many bytes a block has, 4096 |
| 24 | 8 | how many blocks the disk has |
| 32 | 8 | the generation, which is one more in each new header |
| 40 | 24 | the root directory: its length, block and checksum |
| 64 | | zeros |
| 4088 | 8 | the checksum of the rest of the block |

There are three versions so that a later version of the format can add things without stopping older code
from using the disk. Older code can then read and write the disk, or only read it, depending on what was
added.

## the contents of a file or directory

A file or directory is recorded as three numbers: its length, the number of a block, and that block's
checksum.

- If the length is up to 4096 bytes, the block has the contents.
- If it is longer, the block has 256 pairs. Each pair is the number of another block and its checksum. One
  level of pairs is enough for 1 MB, two levels for 256 MB, and so on. The length determines how many levels
  there are.

A block number of 0 stands for zeros that aren't stored.

Every block has a checksum in the block that leads to it, so damage is found when the block is read.

## a directory

A directory's contents are a series of records, one for each file or directory in it:

| offset | length in bytes | contents |
|---|---|---|
| 0 | 2 | the length of the record. Later versions can add something after the name |
| 2 | 1 | 1 for a file, 2 for a directory |
| 3 | 1 | 0 |
| 4 | 24 | its length, block number and checksum |
| 28 | 2 | the length of its name in bytes |
| 30 | | the name, in UTF-8: 1 to 255 bytes, without `/` or anything below a space, and not `.` or `..` |

## which blocks are free

The disk doesn't have a list of free blocks. Opening a disk finds them by reading all the directories and
the blocks of pairs, which is about one block for each megabyte of files. So the list can't be wrong.

## what it doesn't have

The format doesn't have links, owners, permissions or times. A program can only use the directories that it
has a handle for, so files don't need permissions. The kernel doesn't know the date, so it can't record times.
