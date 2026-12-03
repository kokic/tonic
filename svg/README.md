# Standalone SVG

Import `kokic/katex-parser/svg` alongside `kokic/katex-parser` (aliased here as `@katex`). Both inline and display rendering consume the parser's nodes directly:

```moonbit
let nodes = @katex.parse("\\frac{a+b}{c}")
let markup = @svg.render(nodes)
```

For a display equation, pass `settings=@katex.Settings::make(display_mode=true)` to `parse` and `display_mode=true` to `render`. The SVG uses NewCM outlines rather than `<text>`; its `viewBox` is in 1000 units per em, and `vertical-align` places it on the surrounding text baseline. No MathJax installation, browser measurement, or system font lookup is involved.

`render` raises `MissingGlyph(character, variant)` for characters outside the bundled font data and `Unsupported(reason)` for external images and explicit line breaks outside arrays. Equation numbering requires document state and is not generated; explicit tags are drawn. HTML attributes are not applied. Some KaTeX-only decorations and long horizontal arrows use constructed shapes rather than MathJax outlines. Accent skew, text shaping, and box padding (e.g. `cases` and `\\fbox`) may differ. Tags use the formula width rather than a surrounding page width. The viewport represents TeX advance, not an ink bounding box: overlapping material such as `\\llap` can extend outside it.

Font coverage and licensing: [`font/NOTES.md`](font/NOTES.md) and [`font/NOTICE`](font/NOTICE).
