// Two pages with a header, a footer that counts pages ("1 of 2"),
// two text columns that flow from page to page, and a floating title.
#set page(
  width: 15cm, height: 15cm,
  margin: (x: 12mm, top: 20mm, bottom: 18mm),
  columns: 2,
  header: [
    #set text(size: 8pt, fill: luma(90))
    #block(width: 100%, inset: (bottom: 1.5mm), stroke: (bottom: 0.5pt + luma(160)))[
      Riverside Rowing Club #h(1fr) Newsletter · Spring 2026
    ]
  ],
  footer: context [
    #set text(size: 8pt, fill: luma(90))
    #h(1fr) #counter(page).display("1 of 1", both: true) #h(1fr)
  ],
)
#set text(size: 9.5pt)
#set par(justify: true)
#show heading: set text(size: 11pt)

#place(top, scope: "parent", float: true)[
  #text(size: 20pt, weight: "bold")[Back on the water]
  #v(-2mm)
  _News, results and the summer regatta_
]

= Season opener
After a long winter on the rowing machines, all four crews returned to
the river in March. The new launch ramp, built by members over three
weekends, has already halved the time it takes to get a boat afloat.

Thank you to everyone who carried timber, poured concrete or simply
brought soup. The ramp will be named after our longest-serving coach,
who has spent forty years shouting encouragement from the towpath.

= Results
The women’s coxed four won their division at the Eastbridge Head by
eleven seconds. The junior double sculls placed third in a field of
nineteen, their best result to date.

The veterans’ eight, rowing together for the first time in six years,
finished the course and — in their own words — “mostly in a straight
line”.

= Coaching
Learn-to-row courses start on the first Saturday of every month.
Places are limited to eight per course; booking opens two weeks ahead.


= Summer regatta
Our regatta returns on the second weekend of July, with 14 events over
two days. We need volunteers for umpiring, timing, catering and
marshalling the car park.

Sign-up sheets are on the boathouse noticeboard. First-time volunteers
are paired with an old hand, and every volunteer gets a club T-shirt.

= Boat names
The two new single sculls need names. Suggestions so far include
_Kingfisher_, _Second Wind_ and _Not Again_. Vote at the bar.

= From the captain
Every season brings new faces to the boathouse, and this spring we
welcomed twenty-three novices — the most since the club was founded.
Please say hello, offer a hand with the boats and share the kettle.

A reminder that the river rises quickly after rain. Check the flag on
the boathouse door before every outing: green means go, amber means
experienced crews only, and red means it is a good day for the gym.

= Membership
#table(columns: (1fr, auto), stroke: none, inset: (x: 0pt, y: 1.2mm),
  [Adult], [£180 a year],
  [Junior (under 18)], [£60 a year],
  [Social member], [£25 a year],
)
Fees are due by 1 May. Ask the treasurer about paying in instalments.

= Diary
- 12 April — spring clean of the boathouse
- 3 May — club time trial
- 21 June — midsummer paddle and barbecue
- 11–12 July — summer regatta
