# the raster fonts

Each `.font` file is [Fira Code](https://github.com/tonsky/FiraCode) Regular 6.002 drawn at one size, for a screen of text. `font.ghul`
reads them. To make them again, run `make.sh`.

They are under the [SIL Open Font License](OFL.txt), not this repository's MIT license. Each file has Fira Code's copyright in it. If you
copy a font, or something that has one in it, include `OFL.txt`. Fira Code's authors don't endorse these versions.

| cell in pixels | screen for 160 columns or more |
|---|---|
| 8x16 | 1280 wide |
| 10x20 | 1600 |
| 12x24 | 1920 |
| 16x32 | 2560 |
| 20x40 | 3200 |

The console starts with 16x32 on a wider screen too. It uses 20x40 only if you make the text larger.

The characters are Latin, Greek, Cyrillic, punctuation, arrows, mathematics, boxes and shapes. Fira Code doesn't have ∘ ⊕ ⊗ ⊙ and ⋅, so
`make.sh` draws those itself.

## ligatures

A ligature is a run of characters that are drawn joined. It takes as many cells as it has characters, so the rest of the line doesn't move. There are two
settings for which ligatures are drawn:

- **usual:** the ones that still look like what you type, such as `->`, `|>`, `!=` and `..`
- **all:** also `=~`, `!~`, `/\` and `\/`, which then look like ≈, ≉, ∧ and ∨

## the file

This is version 1 of the format. A number has 4 bytes, with the lowest byte first, and is never negative. The parts of the file are in this order:

| part | contents |
|---|---|
| start | `ghul font 1` and a line feed |
| header | six numbers: a cell's width and height in pixels, how many cells there are, how many ranges, how many ligatures, and how many bytes the notice has |
| ranges | ranges of characters, in order, with three numbers each: the first character, how many characters there are, and the cell of the first |
| ligatures | the max_ligature_length first, with seven numbers each: 1 if it is in the usual setting or 2 if it is only in all, the first cell, how many characters it has, and the four characters. If there are fewer than four, the rest are 0 |
| notice | the copyright and the license, in UTF-8 |
| cells | the rows of each cell from the top, with two pixels in each byte. The left pixel is in the high four bits. The value of a pixel is how much of it is covered, from 0 to 15 |

Cell 0 is for a character that the font doesn't have. Cells 1 and 2 are for a character that the font doesn't have and that is two cells wide.
