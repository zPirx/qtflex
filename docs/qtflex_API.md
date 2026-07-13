<!-- qtflex API doc - the extraction freeze artifact. The API described here is
     FROZEN; the PyPI carve-out copies these modules verbatim. ASCII-only. -->

# qtflex - responsive width adaptation for Qt

Three cooperating pieces + a binding shim. No Qt package does tier/priority
label-collapse (the gap qtflex fills). Pattern: a CONTAINER measures and
broadcasts a width CLASS; consumers (bars, headers) decide what the class
means for them.

## Modules

### qtcompat
Minimal binding shim: PySide6 > PySide2 > PyQt6 > PyQt5, first importable wins.
Re-exports only the symbols qtflex uses; `Signal` normalized (PySide Signal /
PyQt pyqtSignal). `QT_BINDING` names the active binding. Zero deps by design
(not qtpy - the surface is tiny). CAVEAT: only PySide6 has run live; the other
three paths are untested claims until smoked.

### ResponsiveContainer (responsive_container.py)
A width-broadcasting parent - CSS media query for Qt, but CONTENT-driven, not
magic px. `width_class_changed(str)` emits 'full' | 'compact' | 'min':
- full:    avail >= natural width of member children
- compact: avail >= 60% of natural
- min:     below
API: `add(w, member=True)` (member widths define breakpoints), `add_layout`,
`add_stretch`, `layout_box()`, `width_class` property.
HARD LESSON (629-638): a Qt container cannot shrink below its children's
minimumSizeHint - so it sets Ignored h-policy and classifies against the
RESIZE EVENT width (`e.size().width()`), never `self.width()`.

### ResponsiveBar (responsive_bar.py)
Action bar that degrades gracefully, in order:
1. PROMOTE: restore wider label tiers while they fit (hysteresis loop, guard 64)
2. spacing: max_spacing -> min_spacing
3. DEMOTE: widest button with a shorter tier drops one tier (repeat)
4. SPILL: at the tier floor, lowest-priority buttons hide into a '»' QMenu
   (menu label = shortest tier, click = original handler); never fully empty -
   the highest-priority button always stays visible.
API:
- `add_button(tiers, tooltip, on_click, style, cursor, priority=100)` -
  tiers = list widest->shortest; `{n}` templates supported via `set_count(btn, n)`.
  Lower priority spills first. Returns the QPushButton.
- `add_widget(w)` - fixed pass-through (dropdown/LED), never demoted.
- `add_stretch()`.
- `subscribe_to(container)` - container-driven mode: layout follows the
  container's width, bars sharing one container demote in concert. Without it,
  the bar self-measures via its own resizeEvent.
Constructor: `min_spacing=1, max_spacing=6, margins=(5,0,5,5), spill=True,
demote="staged", compact_counts=False`.
- `spill=False`: buttons stop at the shortest tier, no '>>' overflow menu.
- `demote="staged"`: target-fraction staged demote + strict deepest-first
  promote with a hysteresis band (no oscillation). `"uniform"` is stubbed
  (0.2.0 decision owed).
- `compact_counts=True`: `{n}` templates render 1082 -> 1.1k, 2300000 -> 2.3M.
- No-container concert mode: without `subscribe_to`, the bar self-measures via
  its own resizeEvent; with a shared container, bars demote in concert off the
  container's `width_changed(int)` (every resize, not class transitions).

### ResponsiveHeader (responsive_header.py)
Column collapse for QTreeView/QTreeWidget, same priority vocabulary. `apply(cls)`:
full = all shown; compact = hide 1 lowest-priority col; min = hide half. Col 0
never hidden; unlisted cols default priority 100. `subscribe_to(container)`
joins the same width-class broadcast.

## Wiring pattern (the standard, ROADMAP s9)

    cont = ResponsiveContainer()
    bar = ResponsiveBar(); cont.add(bar)
    bar.subscribe_to(cont)
    hdr = ResponsiveHeader(tree, {2: 10, 3: 20}); hdr.subscribe_to(cont)

## Live consumers (craftwerk)
explorer footer bar (634/641), panel_base top toolbar (635/636), terminal
header (639, spacing+dropdown via container).

## FloorCap - stop child widgets from hard-flooring your window

Qt sums every child's `minimumSizeHint` into the window's hard minimum; a
multi-pane panel can silently block window-edge resize at ~window width.
`setSizePolicy(Ignored)` does NOT shrink the hint - only an override does.

```python
from qtflex import FloorCap, floor_cap

class MyPanel(FloorCap, QWidget):   # mixin form
    FLOOR_W = 200

Capped = floor_cap(SomePanel, w=200)  # wrapper form
```

## LAYOUT-ADD CONTRACT (added 2026-07-06 - the buttons-vanish scar)

A no-container `ResponsiveBar` self-measures via its OWN resizeEvent, so it must
be given WIDTH by the parent layout or it collapses to zero (buttons invisible).
The WORKING pattern (chat.py rows, copy/save/clear/compact-now):

    bar.add_button(...); bar.add_button(...)
    bar.add_stretch()              # INNER qtflex stretch - absorbs free width
    layout.addWidget(bar, 1)       # factor 1 gives the bar width to fill

Do NOT: `addWidget(bar)` with no factor (collapses to 0), NOR `addWidget(bar,1)`
WITHOUT an inner `add_stretch()` (bar fills and SPREADS its buttons edge-to-edge).
The inner stretch packs buttons left; the outer factor 1 gives the bar its width.
Three blind attempts on the agent titlebar chased this - grep a WORKING consumer
row before wiring a new bar (READ_FIRST s14 prior-art rule).
