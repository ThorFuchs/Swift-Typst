// Variables, a function, a loop and a conditional generate a table.
#set page(width: 11cm, height: auto, margin: 8mm)

#let n = 6
#let cell(value) = if calc.rem(value, n) == 0 { strong(str(value)) } else { str(value) }

= Times table up to #n

#table(
  columns: n + 1,
  align: center,
  [×], ..range(1, n + 1).map(str),
  ..for row in range(1, n + 1) {
    (str(row),) + range(1, n + 1).map(col => cell(row * col))
  },
)
