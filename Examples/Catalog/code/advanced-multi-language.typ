// Several languages in styled blocks, with line numbers added by a show
// rule on raw.line and a language tag in the corner.
#set page(width: 16cm, height: auto, margin: 9mm)
#set text(size: 10pt)

#show raw.where(block: true): it => block(width: 100%, fill: luma(246), inset: (x: 4mm, y: 3mm),
  radius: 2mm, stroke: 0.5pt + luma(220))[
  #place(top + right, dx: 1mm, dy: -1mm, text(size: 7pt, fill: luma(120), upper(it.lang)))
  #set text(size: 8.5pt)
  #it
]
#show raw.line: it => {
  box(width: 6mm, align(right, text(fill: luma(160), str(it.number))))
  h(3mm)
  it.body
}

== A Swift model
```swift
struct Ferry: Identifiable {
    let id: Int
    var name: String
    var departures: [Date] = []

    func next(after now: Date) -> Date? {
        departures.first { $0 > now }
    }
}
```

== The same idea in Rust
```rust
struct Ferry { id: u32, name: String, departures: Vec<u64> }

impl Ferry {
    fn next(&self, now: u64) -> Option<u64> {
        self.departures.iter().copied().find(|&t| t > now)
    }
}
```

== Configuration and shell
#grid(columns: (1fr, 1fr), gutter: 4mm,
  ```json
  {
    "route": "Harbour – Isle",
    "crossings": 6,
    "bikes": true
  }
  ```,
  ```sh
  # fetch the timetable
  ferry sync --route isle
  ferry list --today | sort
  ```,
)
