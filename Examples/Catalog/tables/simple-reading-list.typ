// A basic table: columns, a header row and alignment.
#set page(width: 12cm, height: auto, margin: 8mm)

#table(
  columns: (auto, 1fr, auto),
  align: (right, left, center),
  table.header[*\#*][*Book*][*Pages*],
  [1], [The Salt Road Atlas], [312],
  [2], [Notes from a Tide Pool], [208],
  [3], [A Year of Bread], [276],
  [4], [Small Engines, Big Skies], [354],
)
