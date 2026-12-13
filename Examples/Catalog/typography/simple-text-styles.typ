// The everyday text styles: emphasis, size, color, decoration and small caps.
#set page(width: 12cm, height: auto, margin: 8mm)

= Text styles

Typst writes *strong* and _emphasized_ text with markup, and everything
else with the `text` function: #text(size: 14pt)[bigger],
#text(fill: rgb("#0D9488"))[colored], #text(weight: "semibold")[semibold]
and #text(style: "italic", weight: "bold")[bold italic].

Decorations: #underline[underlined], #overline[overlined],
#strike[struck through], #highlight[highlighted] and #smallcaps[Small Caps].

Super#super[script] and sub#sub[script] sit beside the
#text(tracking: 0.2em)[letter-spaced] and #upper[uppercase] variants.
