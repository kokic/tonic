# NewCM SVG font data

This package vendors SVG outlines, metrics, and delimiter tables generated from
the npm packages

- `@mathjax/mathjax-newcm-font@4.1.3`
- `@mathjax/src@4.1.3`

The MoonBit package uses the bundled data directly; neither MathJax nor the font generator is required to build or render.

## Public API

```moonbit
pub(all) struct Glyph {
  w : Double
  h : Double
  d : Double
  ic : Double
  path : String
}

pub fn lookup(ch : Char, variant : String) -> Glyph?
```

- `w`, `h`, `d`, `ic` are in em.  `h` is above the baseline, `d` below it.
- `path` is a complete SVG `d` attribute: y points **up**, one em is 1000
  units, and the data is wrapped in `M...Z`.  It is the same outline that
  MathJax writes as `'M' + p + 'Z'`.
- Text layout normally places the path at the pen position and flips y once at
  the SVG root (`transform="scale(1,-1)"`), exactly as `svg/box.mbt` does.
- A spacing glyph has `path == ""` and a non-zero `w`.

Variant names are MathJax names:

`normal`, `bold`, `italic`, `bold-italic`, `double-struck`, `fraktur`,
`bold-fraktur`, `script`, `bold-script`, `sans-serif`, `bold-sans-serif`,
`sans-serif-italic`, `sans-serif-bold-italic`, `monospace`, and the internal
`-smallop`, `-largeop`, `-size3`..`-size7`, `-ex-md`, `-lf-tp`, `-rt-bt`,
`-tex-mathit`, `-tex-calligraphic`, `-tex-bold-calligraphic`, `-tex-oldstyle`,
`-tex-bold-oldstyle`, `-tex-variant`.

`auto`, `""`, and common KaTeX/MathJax spellings such as `mathrm`, `mathbf`,
`mathit`, `boldsymbol`, `mathbb`, `mathfrak`, `mathscr`, `mathsf`, `mathtt`,
`mathcal`, `cal`, `main`, and `ams` are normalised to the names above.

Basic Latin letters, digits, and Greek letters are first mapped into the Math
Alphanumerics block, matching MathJax's `VariantSmp`/`SmpRemap` rules.  Thus
`lookup('A', "double-struck")` returns the `𝔸` glyph, and
`lookup('A', "bold")` returns the `𝐀` glyph.  Holes such as script B (`ℬ`)
are handled.  Variants inherit in the same order as MathJax
(`bold-italic` → `bold` → `italic` → `normal`, etc.), so a style falls back to
the roman glyph when a styled one does not exist.

### Fixed-size and stretchy delimiters

```moonbit
pub(all) struct Delimiter {
  vertical : Bool
  sizes : Array[Double]
  size_chars : Array[Char]
  size_variants : Array[String]
  stretch : Array[Char]
  stretch_variants : Array[String]
  h : Double
  d : Double
  w : Double
  ext : Double
  min_size : Double
  hd : Array[Double]
  full_ext : Array[Double]
}

pub fn delimiter(ch : Char) -> Delimiter?
pub fn size_variant(index : Int) -> String
pub fn stretch_variant(index : Int) -> String
pub fn size_variant_count() -> Int
```

For a delimiter size index `i`, draw `size_chars[i]` from variant
`size_variants[i]` with target size `sizes[i]`.  `size_variant(i)` and
`stretch_variant(i)` expose MathJax's eight size variants and five stretchy
variants by index.  `hd` is the extender's original `[h, d]`; `full_ext` is
present for the few arrows that require full-size extenders.  A zero entry in
`stretch` means the middle part is absent.  The `c` alias (for example `-` →
`−`) is already resolved in `size_chars` and `stretch`.

If a character is not a delimiter, `delimiter(ch)` returns `None`.  Fixed-size
glyphs themselves are still available through `lookup` with the corresponding
size variant.

## Coverage

Selected from the complete NewCM dump:

- `normal`: ASCII, Latin-1, Latin Extended-A, spacing and combining accents,
  Greek, general punctuation, full Cyrillic, Math Alphanumerics, all KaTeX
  symbol registry characters present in NewCM, the PUA accent ranges used by
  NewCM, delimiter characters and stretchy parts.
- `bold`, `italic`, `bold-italic`, `sans-serif`, `bold-sans-serif`,
  `sans-serif-italic`, `sans-serif-bold-italic`, `monospace`: ASCII, Latin-1,
  Latin Extended-A, accents, Greek, KaTeX registry characters, Math
  Alphanumerics (reached through `normal`).  Cyrillic is normal-only.
- Letter variants (`double-struck`, `fraktur`, `bold-fraktur`, `script`,
  `bold-script`) contain their own handful of characters; their letters come
  from the Math Alphanumerics block through the variant chain.
- `-smallop`, `-largeop`, `-size3`..`-size7`, `-ex-md`, `-lf-tp`, `-rt-bt`,
  and the `-tex-*` variants are included in full, including assembly parts.

Total: 8662 glyphs, about 2.4 MB of generated MoonBit source.  Paths are
nibble-packed (the NewCM path alphabet has exactly 16 symbols) and decoded on
demand; metrics are stored as 1/1000 em integers in the same record.

## Known limitations

- `dx`, `sk`, and `oc` from MathJax's `CharOptions` are not part of `Glyph`.
  `dx` is a script-placement hint rather than part of the outline; the path is
  stored unshifted, as in MathJax's SVG output.
- The two composite glyphs in `-tex-variant` (`ª`, `º`, which reference
  `"a̲"` and `"o̲"`) are flattened into a single path.  Each child subpath is
  explicitly closed before concatenation, so filling and stroking remain
  correct.
- The per-variant inheritance chain is applied both to glyphs and to Math
  Alphanumeric remapping entries.  For example, `double-struck` has no Greek
  base of its own, so it inherits bold's Greek mapping; `-tex-calligraphic` has
  an own `A` glyph, which shadows italic's mapping.  A missing styled glyph
  falls back to the variant's parents and eventually to `normal`.
- Latin Extended-B and later, Greek Extended, Hebrew, Arabic, Devanagari,
  Cherokee, Braille, IPA/phonetics, and the large miscellaneous symbol blocks
  outside the KaTeX registry are not vendored.  Styled Cyrillic also falls back
  to `normal`.  `lookup` returns `None` when the chain has no glyph.
- Three KaTeX registry characters do not exist in NewCM 4.1.3: U+24C8,
  U+E131, and U+E237.
- Metrics are rounded to 1/1000 em, matching the precision in the upstream
  SVG data.
- Dynamic font loading is not implemented; the data is a static snapshot.

## License

See `NOTICE` for provenance. The package declares Apache-2.0; the embedded New Computer Modern outlines carry the GUST Font License (see `LICENSE-GUST-FONT-LICENSE.txt` and `LICENSE-LPPL-1.3c.txt`).
