// A code walkthrough: highlighted lines, numbered callouts attached to
// lines by a show rule, a matching legend, and a terminal card.
#let indigo = rgb("#4F46E5")
#let amber = rgb("#F59E0B")
#let teal = rgb("#0D9488")
#let slate = rgb("#334155")

#set page(width: 18cm, height: auto, margin: 11mm, fill: rgb("#FAFAFF"))
#set text(font: "Libertinus Serif", size: 10.5pt, fill: slate)
#set par(justify: true)

#let highlighted = (12, 13)
#let callouts = ("4": 1, "11": 2, "14": 3)
#let marker(n) = box(baseline: 20%, circle(radius: 2.1mm, fill: indigo, stroke: none,
  align(center + horizon, text(font: "DejaVu Sans Mono", size: 6.5pt, weight: "bold", fill: white, str(n)))))

// Each source line becomes one grid row: number, highlighted code, callout.
#let walkthrough(code) = {
  let lines = code.text.split("\n")
  block(width: 100%, fill: white, radius: 3mm, stroke: 0.6pt + indigo.lighten(70%), clip: true, {
    set block(spacing: 0pt)
    block(width: 100%, fill: indigo.lighten(90%), inset: (x: 4mm, y: 2.5mm), {
      stack(dir: ltr, spacing: 1.6mm, ..(rgb("#F97362"), amber, teal).map(c => circle(radius: 1.4mm, fill: c)))
      place(center + horizon, text(font: "DejaVu Sans Mono", size: 8pt, fill: indigo)[bucket.py])
    })
    set text(size: 8.6pt)
    pad(y: 2.5mm, grid(
      columns: (11mm, 1fr, 9mm),
      rows: 4.8mm,
      align: horizon,
      inset: (x: 1.5mm),
      fill: (_, y) => if (y + 1) in highlighted { amber.lighten(82%) },
      ..lines.enumerate().map(((i, line)) => {
        let n = i + 1
        let hot = n in highlighted
        (
          align(right, text(font: "DejaVu Sans Mono", fill: if hot { amber.darken(30%) } else { luma(165) }, str(n))),
          raw(line, lang: code.lang),
          if str(n) in callouts { place(horizon + center, marker(callouts.at(str(n)))) },
        )
      }).flatten(),
    ))
  })
}

#text(font: "DejaVu Sans Mono", size: 8pt, tracking: 0.14em, fill: indigo)[CODE WALKTHROUGH · 03]
#v(-1mm)
#text(size: 22pt, weight: "bold")[A token bucket in twenty lines]
#v(-1mm)
#text(style: "italic", size: 12pt)[How a ferry booking API keeps a burst of requests from sinking the ship.]
#v(3mm)

#walkthrough(```python
import time

class TokenBucket:
    def __init__(self, rate: float, capacity: int):
        self.rate = rate            # tokens added per second
        self.capacity = capacity    # largest burst allowed
        self.tokens = float(capacity)
        self.stamp = time.monotonic()

    def allow(self, cost: int = 1) -> bool:
        now = time.monotonic()
        elapsed, self.stamp = now - self.stamp, now
        self.tokens = min(self.capacity, self.tokens + elapsed * self.rate)
        if self.tokens >= cost:
            self.tokens -= cost
            return True
        return False

bucket = TokenBucket(rate=5, capacity=10)
print([bucket.allow() for _ in range(12)].count(True))
```)

#v(3mm)
#let note(n, body) = grid(columns: (7mm, 1fr), marker(n), par(justify: false, body))
#grid(columns: (1fr, 1fr, 1fr), gutter: 5mm,
  note(1)[*Two knobs.* The rate sets the long-run speed; the capacity sets how big a burst may be.],
  note(2)[*Lazy refill.* No timer thread: tokens are topped up only when someone asks.],
  note(3)[*Spend or refuse.* A request either pays its cost now or is turned away at once.],
)

#v(3mm)
#block(width: 100%, fill: slate, radius: 3mm, inset: 4mm)[
  #set text(font: "DejaVu Sans Mono", size: 8.5pt, fill: rgb("#E2E8F0"))
  #text(fill: teal.lighten(40%))[\$] python3 bucket.py \
  #text(fill: amber)[10] #h(2mm) #text(fill: rgb("#94A3B8"))[\# twelve requests, a burst of ten allowed]
]
