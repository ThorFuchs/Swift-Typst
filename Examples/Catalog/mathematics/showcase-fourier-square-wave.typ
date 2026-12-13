// Lecture-note style page: a theorem box, colored terms inside equations,
// a derivation, and a plot of partial sums computed in Typst itself.
#let indigo = rgb("#4F46E5")
#let teal = rgb("#0D9488")
#let coral = rgb("#F97362")
#let amber = rgb("#F59E0B")
#let slate = rgb("#334155")

#set page(width: 17cm, height: auto, margin: (x: 13mm, y: 12mm), fill: rgb("#FCFCFF"))
#set text(font: "STIX Two Text", size: 10.5pt, fill: slate)
#set par(justify: true, leading: 0.66em)
#set math.equation(numbering: "(1)")
#show math.equation: set text(fill: slate)

#let tag(body) = text(font: "DejaVu Sans Mono", size: 7.5pt, tracking: 0.14em, fill: indigo, upper(body))
#let theorem(title, body) = block(width: 100%, fill: rgb("#EEF2FF"), inset: 5mm, radius: 2mm,
  stroke: (left: 3pt + indigo))[#tag(title) #v(1mm) #body]

#tag[Signals and series · note 7]
#v(0mm)
#text(size: 24pt, weight: "bold")[Building a square wave from sines]
#v(1mm)
#text(style: "italic", size: 12pt, fill: slate.lighten(25%))[Why a handful of odd harmonics already looks almost square.]
#v(4mm)

#theorem[Fourier series][
  A $2 pi$-periodic function $f$ with finitely many jumps is the sum of its
  harmonics,
  $ f(x) = a_0 / 2 + sum_(k=1)^infinity (a_k cos k x + b_k sin k x), quad
    b_k = 1 / pi integral_(-pi)^pi f(x) sin k x dif x. $ <eq-series>
]

#v(3mm)
For the square wave $f(x) = op("sgn")(sin x)$ the function is odd, so every
$a_k$ vanishes. Splitting the integral in @eq-series at zero gives

$ b_k = 2 / pi integral_0^pi sin k x dif x
      = 2 / (k pi) (1 - cos k pi)
      = cases(#text(fill: indigo)[$4 / (k pi)$] & quad k "odd", 0 & quad k "even") $

and therefore the series keeps only the odd terms:

$ f(x) = 4 / pi (
  #text(fill: teal)[$sin x$]
  + #text(fill: amber)[$(sin 3x) / 3$]
  + #text(fill: coral)[$(sin 5x) / 5$] + dots.c ). $ <eq-square>

#let W = 128mm
#let H = 52mm
#let ymax = 1.45
#let sx(x) = x / (2 * calc.pi) * W
#let sy(y) = H / 2 - y / ymax * H / 2
#let partial(n, x) = 4 / calc.pi * range(1, n + 1, step: 2).map(k => calc.sin(k * x) / k).sum()
#let xs = range(0, 361).map(i => i / 360 * 2 * calc.pi)
#let trace(n, color, width) = curve(stroke: (paint: color, thickness: width, join: "round"),
  curve.move((sx(0), sy(partial(n, 0)))),
  ..xs.slice(1).map(x => curve.line((sx(x), sy(partial(n, x))))))

#v(2mm)
#figure(
  pad(left: 7mm, right: 3mm, bottom: 7mm, box(width: W, height: H, {
    for y in (-1, 0, 1) {
      place(line(start: (0pt, sy(y)), end: (W, sy(y)),
        stroke: (paint: slate.lighten(if y == 0 { 40% } else { 75% }), thickness: 0.5pt, dash: if y == 0 { none } else { "dashed" })))
      place(dx: -6mm, dy: sy(y) - 1.6mm, text(size: 7.5pt, fill: slate.lighten(30%), str(y).replace("-", "−")))
    }
    for (i, lbl) in ("0", $pi / 2$, $pi$, $(3 pi) / 2$, $2 pi$).enumerate() {
      place(dx: sx(i * calc.pi / 2) - 3mm, dy: H + 1mm, box(width: 6mm, align(center, text(size: 7.5pt, lbl))))
    }
    place(curve(stroke: 0.9pt + slate.lighten(55%),
      curve.move((sx(0), sy(1))), curve.line((sx(calc.pi), sy(1))),
      curve.line((sx(calc.pi), sy(-1))), curve.line((sx(2 * calc.pi), sy(-1)))))
    place(trace(1, teal, 1pt))
    place(trace(3, amber, 1pt))
    place(trace(15, indigo, 1.4pt))
  })),
  caption: [Partial sums of @eq-square with one (#text(fill: teal)[teal]),
    two (#text(fill: amber)[amber]) and eight (#text(fill: indigo)[indigo]) odd harmonics.],
)

#v(2mm)
#set math.equation(numbering: none)
#grid(columns: (1fr, 1fr), gutter: 8mm,
  [
    #tag[Gibbs phenomenon] #v(1mm)
    Near each jump the partial sums overshoot by about
    $ 1 / pi integral_0^pi (sin t) / t dif t - 1 / 2 approx 0.0895 $
    of the jump height, no matter how many terms are added.
  ],
  [
    #tag[Energy check] #v(1mm)
    Parseval’s identity turns the coefficients into a classic sum:
    $ 1 / pi integral_(-pi)^pi f^2 dif x = sum_(k "odd") (4 / (k pi))^2
      ==> sum_(k "odd") 1 / k^2 = pi^2 / 8. $
  ],
)
