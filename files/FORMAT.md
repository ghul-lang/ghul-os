# the format of files on a disk

Version 1. The code is `volume.ghul`.

A disk is numbered blocks of 4096 bytes. Numbers have their lowest byte first.

**Nothing in use is overwritten.** A change goes to blocks that are free, and a new header then makes it
the current state in one write. If the power goes off before that write, the old state is all still there.
So there is no journal, and nothing to repair.

## the header

Blocks 0 and 1 each have a header. The one with the higher generation, of those whose checksum is right,
says what is on the disk. A new one is written over the other.

| at | bytes | what |
|---|---|---|
| 0 | 8 | `ghulfile` |
| 8 | 4 | the version that wrote it |
| 12 | 4 | the oldest version that can read this disk |
| 16 | 4 | the oldest version that can write to it |
| 20 | 4 | the bytes in a block, 4096 |
| 24 | 8 | how many blocks there are |
| 32 | 8 | the generation, one more each time |
| 40 | 24 | the root directory: its length, block and checksum |
| 64 | | zeros |
| 4088 | 8 | the checksum of what is before it |

The three versions are separate so that a later one can add something that this one can ignore, or can
ignore as long as it only reads.

## bytes of any length

A file's bytes, and a directory's, are a length, a block and that block's checksum. Up to 4096
bytes are in the block. For more, the block has 256 pairs of a block and its checksum, each for a 256th of
the greatest length: 1 MB with one level of these, 256 MB with two, and so on. The length says how many
levels there are. A block that is 0 stands for zeros that aren't stored.

Everything is reached through a checksum, so damage is found when it is read.

## a directory

Its bytes are one record after another:

| at | bytes | what |
|---|---|---|
| 0 | 2 | the length of the record. What comes after the name is for later versions |
| 2 | 1 | 1 for a file, 2 for a directory |
| 3 | 1 | 0 |
| 4 | 24 | its length, block and checksum |
| 28 | 2 | the bytes in its name |
| 30 | | the name, in UTF-8: 1 to 255 bytes, without `/` or anything below a space, and not `.` or `..` |

## which blocks are free

The disk doesn't say. It is found when the disk is opened, by going through the directories and the
blocks of pairs, about one block for each megabyte. It can't disagree with the files that way.

## what it doesn't have

Links, owners, permissions and times. A program is given the directories it can use as handles, and the
kernel doesn't know the date yet.
