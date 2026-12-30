# The reader

This shows **plain text** and *Markdown*. Text can be **bold**, *italic*, `code` or ~~struck out~~, and a paragraph is wrapped to the
width of the window.

## Links

Point at a link to see where it leads: [the ghūl website](https://ghul.dev), [another file](docs/apps.md), or
<https://github.com/ghul-lang/ghul>. A picture is shown as its description: ![a clock](clock.png)

### Lists

- An item
- An item with others in it
  1. First
  2. Second, with `some code`
- [x] Done
- [ ] Not done yet

> A quote has a line beside it.
>
> > This is a quote in a quote.

### A table

| Key | What it does | Works in |
|:----|--------------|:--------:|
| Page Down | scrolls by a page | both |
| Right | goes to the next link, and shows where it leads | Markdown |

---

```ghul
use default

for i in 1::3 do
    write_line("number {i}")
od
```
