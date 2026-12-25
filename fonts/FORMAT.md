# the raster fonts

Each `.font` file is [Fira Code](https://github.com/tonsky/FiraCode) Regular 6.002 drawn at one size, for a screen of text. `font.ghul`
reads them, and `make.sh` makes them again.

They are under the [SIL Open Font License](OFL.txt), not this repository's MIT license. Each file has Fira Code's copyright in it. If you
copy a font, or something that has one in it, include `OFL.txt`. Fira Code's authors don't endorse these versions.

| cell in pixels | screen for 160 columns or more |
|---|---|
| 8x16 | 1280 wide |
| 10x20 | 1600 |
| 12x24 | 1920 |
| 16x32 | 2560 |
| 24x48 | 3840 |

The characters are Latin, Greek, Cyrillic, punctuation, arrows, mathematics, boxes and shapes. Fira Code doesn't have ∘ ⊕ ⊗ ⊙ and ⋅, so
`make.sh` draws those itself.

## ligatures

Some runs of characters are drawn joined. Each one takes as many cells as it has characters, so only what the cells show is different.

- **usual:** those that still look like what you type, such as `->`, `|>`, `!=` and `..`
- **all:** also `=~`, `!~`, `/\` and `\/`, which then look like ≈, ≉, ∧ and ∨

## the file

Version 1. A number is 4 bytes with the lowest first, and is never negative.

| part | what |
|---|---|
| start | `ghul font 1` and a line feed |
| header | six numbers: a cell's width and height in pixels, how many cells there are, how many ranges, how many ligatures, and how many bytes the notice has |
| ranges | three numbers each, in order: the first character, how many follow each other, and the cell of the first |
| ligatures | seven numbers each, the longest first: 1 for usual or 2 for all, the first cell, how many characters, and the four characters. If there are fewer, the rest are 0 |
| notice | the copyright and the license, in UTF-8 |
| cells | each has its rows from the top, with two pixels to a byte and the left one in the high half. A pixel is how much of it is covered, from 0 to 15 |

Cell 0 is for a character that the font doesn't have. Cells 1 and 2 are the same for a character that is two cells wide.
