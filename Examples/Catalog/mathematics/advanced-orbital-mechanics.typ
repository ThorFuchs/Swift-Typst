// Numbered equations with labels and references, aligned derivations,
// cases, matrices, vectors, sums and integrals.
#set page(width: 15cm, height: auto, margin: 9mm)
#set text(size: 10.5pt)
#set heading(numbering: "1.")
#set math.equation(numbering: "(1)")
#show heading: set text(size: 11.5pt)

= Energy of a circular orbit

A probe of mass $m$ circles a planet of mass $M$ at radius $r$. Gravity
supplies the centripetal force, so

$ (G M m) / r^2 = (m v^2) / r quad ==> quad v = sqrt((G M) / r). $ <eq-speed>

The total energy is the sum of kinetic and potential terms:

$
  E &= 1/2 m v^2 - (G M m) / r \
    &= 1/2 (G M m) / r - (G M m) / r \
    &= - (G M m) / (2 r).
$ <eq-energy>

Substituting @eq-speed into the kinetic term gives @eq-energy: a bound
orbit always has negative energy.

= Rotating the frame

A point in the orbital plane rotates by the angle $phi$ through

$ vec(x', y') = mat(cos phi, -sin phi; sin phi, cos phi) vec(x, y),
  quad det mat(cos phi, -sin phi; sin phi, cos phi) = 1. $

= Piecewise and series

The escape condition depends on the launch speed $v_0$:

$ "trajectory" = cases(
  "ellipse" & "if " v_0 < sqrt(2 G M slash r),
  "parabola" & "if " v_0 = sqrt(2 G M slash r),
  "hyperbola" & "otherwise".
) $

Small oscillations about the orbit are summed as a Fourier series,
$ delta r(t) = sum_(k=1)^infinity a_k cos(k omega t), quad
  a_k = 2 / T integral_0^T delta r(t) cos(k omega t) dif t. $
