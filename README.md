# ESKD TEXT for Allegro PCB Editor

A SKILL tool for Cadence Allegro PCB Editor that writes text in the GOST 2.304 type B font,
the lettering of Russian engineering drawings (ESKD). The letters are plain lines and arcs on
a layer of your choice, copper included, so a Cyrillic label on a board comes out in the
drafting font and stays ordinary Allegro geometry.

![Three texts as ESKD TEXT writes them](sample.png)

*What the tool writes into the design, to scale.*

- Russian Cyrillic, Latin, digits and signs of GOST 2.304.
- Straight text or text on a circle, inward or outward; align left, centre or right;
  tracking; exact height of the copper.
- An optional second layer with its own pen, e.g. a soldermask opening over the copper.
- An optional minimum copper gap between letters. A text that cannot be drawn whole is not
  drawn at all, and the console says why.
- A placed text stays editable: Edit ESKD TEXT brings its settings back, and RMB Cancel
  puts the text back exactly as it was.

## Install

1. Copy the `skill` folder, with `lib` inside it, anywhere, e.g. to `C:/allegro/eskd`.
2. Add a line to your `allegro.ilinit` (in `pcbenv` under your HOME):
   `load( "C:/allegro/eskd/addeskd.il")`
3. Restart Allegro, or type `skill load( "C:/allegro/eskd/addeskd.il")` in its command line.

Do not load Alexander Akulin's original `addeskd.il` in the same session: the commands and
the function names are the same.

## Use

- **Add → ESKD TEXT** (`add_eskd`): type the text in the Options pane and click where it
  goes. The point is the start, middle or end of the text, or the centre of the circle for
  a radial text. RMB: Done, Oops (takes back the last text), Cancel.
- **Add → Edit ESKD TEXT** (`edit_eskd`): pick a text, change it in the Options pane, click
  to move it. RMB Done keeps the change, RMB Cancel puts the text back.

Each text is a group (ESKD1, ESKD2, ...) that can be moved or deleted like any group.

Tested in Allegro 24.1 and 25.1. Not affiliated with Cadence. In Russian: [README.ru.md](README.ru.md).

## Licence

Our code is under the [MIT licence](LICENSE). ESKD TEXT grew out of Alexander Akulin's
`addeskd.il` (© 2012–2020 PCB SOFT). The glyph table, the pen interpreter and the form builder
taken from it keep its terms, "Free use and free modification. No support.", as their files say.
