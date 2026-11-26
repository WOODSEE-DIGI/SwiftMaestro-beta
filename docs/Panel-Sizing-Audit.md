# Panel Sizing Audit

Why panels opened clipped, how the sizes are calculated now, and how to keep
them consistent when adding a panel.

## The two sizing systems

SwiftMaestro has two unrelated kinds of "panel":

| System | Host | Sizes live in | Resize mechanism |
|---|---|---|---|
| **Floating workspace panels** (Apps, Agents, Notes, MaestroDB, Terminal, …) | One `NSWindow` per panel via `WindowGroup("Panel", id: "workspace-panel-window")` | `Sources/Views/PanelSizing.swift` → `WorkspacePanelKind.floatingMinSize` / `floatingDefaultSize` | Native window resize handles; frames persisted by `FloatingWindowFrameStore` |
| **Docked chat sub-panels** (Plans, Tasks, Macros, OSINT Profile) | `ResizablePanelHost` inside `ChatView` | `PanelLayoutState.defaultWidth/minWidth/maxWidth` | Drag dividers; widths persisted in `SwiftMaestro.PanelLayout.paneWidths` |

They do not share constants, so a change to one never silently breaks the
other. Everything below about "window size" refers to the first system.

## The invariant

```
default width  >= min width
default height >= min height
min size       >= what the contents actually need
header controls + leading identity fit inside the default width
```

`PanelSizing.resolvedDefault(for:)` enforces the first two at runtime, so an
accidental edit that makes a default smaller than its floor is corrected
instead of shipping a clipped window.

## The floating panel table

All values are in points. "Content need" is the measurement from the view's own
`.frame(minWidth:minHeight:)` declarations, not a guess.

| Panel | Content need | Min (floor) | Default (open) | Headroom |
|---|---|---|---|---|
| Agents | Icon+label list, toolbar | 240 × 420 | 300 × 720 | +60 × +300 |
| Apps (list/rail) | 1 column + compact header ≈ 110pt | 220 × 160 | 280 × ~540 (snap) | +60 × +380 |
| Apps (grid) | Horizontal grid, `itemWidth 150` + 2×20 padding | 220 × 160 | min(1200, 90% screen) × 520 | large |
| Apps (icons) | 34pt cells + 4pt spacing | 220 × 160 | 320 × 220 | +100 × +60 |
| Agent Chat | Nested Plans/Tasks panes | 720 × 520 | 960 × 720 | +240 × +200 |
| MaestroDAM | 240 tree + 300 preview + 320 meta = 860 | 900 × 620 | 1280 × 820 | +380 × +200 |
| MaestroDB | 200 sidebar + 400 grid/record = 600 | 600 × 480 | 900 × 700 | +300 × +220 |
| Notes.md | 180 tree + ~300 editor = 480 | 480 × 420 | 800 × 640 | +320 × +220 |
| SwiftBrowser | 200 URL field + ~360 chrome = 560 | 560 × 420 | 1000 × 700 | +440 × +280 |
| Generic panel | 180–220 sidebar + ~240 content = 420 | 420 × 360 | 720 × 560 | +300 × +200 |
| Settings | 760 × 780 declared content floor | 760 × 780 | 900 × 1100 (ideal) | +140 × +320 |
| Legacy sub-panel | Header + one list | — | 380 × 520 | — |

The generic `WindowGroup` default is now 720 × 560. It used to be 500 × 700 —
taller than needed but too narrow for MaestroDB (200 sidebar + 300 content) and
MaestroDocs. Per-kind defaults are applied by `FloatingWindowFrameStore` for
Agents and Apps; for other kinds the `WindowGroup` default plus the per-kind
`.frame(minWidth:minHeight:)` is what governs the opening frame.

## Header math — the Apps bug

The old header put its controls in a trailing `.overlay` over the title. That
meant the controls were never compressed, but they could extend past the panel:

```
old trailing cluster (Apps)
  210pt segmented picker
+   6pt spacing
+ ~90pt "Keep on Top" label + icon
+  20pt overlay padding
= ~326pt, plus the leading icon/title underneath

Apps list snap width = 280pt        → overflow by ~46pt
Apps absolute floor  = 220pt        → overflow by ~106pt
```

At the 220pt floor the picker alone consumed 95% of the window before padding,
which is what made the title bar look wider than the panel.

The header is now one `HStack` measured by `GeometryReader`, with the title at
`layoutPriority(-1)` so it is the first thing to truncate, and controls marked
`.fixedSize()` so they stay legible:

```
compact trailing cluster (Apps)
   24pt icon-only view-mode Menu
+   6pt spacing
+  20pt icon-only pin button
=  50pt
+  16pt leading icon + 6 + 4pt spacer + 6 + 20pt padding
= 102pt before the title
→ fits a 220pt panel with ~118pt left for the (truncating) title
```

Switch point: `PanelSizing.compactHeaderThreshold(for:)`:

- **Apps: 430pt** — the full picker + labelled pin button needs ~390pt including
  the leading group and padding; 430 leaves headroom.
- **Everything else: 260pt** — only a labelled pin button to fit.

The compact Apps control is a `Menu` bound to the same `appsLauncher.viewMode`
AppStorage key as the segmented picker, so switching layouts never loses the
selection. The pin button keeps its explanatory `.help` text in both modes.

## Dynamic resizing

Nothing in this change removes or narrows a resize path:

- **Floating windows** — `.windowResizability(.contentMinSize)` on every
  `WindowGroup` plus `WindowSizeConfigurator` inserting `.resizable` gives real
  resize handles. The min floor is mirrored in `.frame(minWidth:minHeight:)`, so
  SwiftUI and AppKit agree on it. Sizes and positions persist through
  `FloatingWindowFrameStore` (500 ms debounce, saved under
  `SwiftMaestro.WindowFrames`), including a separate frame per Apps view mode.
- **Restored frames** are clamped up to `floatingMinSize` and down to the visible
  display, so a frame saved under an older, smaller minimum reopens usable.
- **Apps snaps** are now clamped to the same floor; a small display can no
  longer produce a snap smaller than the panel minimum.
- **Chat sub-panels** — `ResizablePanelHost` dividers clamp using
  `max(leadingMin, total - trailingMax)` / `min(leadingMax, total - trailingMin)`
  so two neighbouring panes can never squeeze each other below their minimums.
  Widths persist globally per panel.

## Adding a panel

1. Add the case to `WorkspacePanelKind` (icon, storage key, display name,
   `minColumnWidth` for the old canvas grid).
2. Measure the new view's intrinsic minimum and add a case to
   `PanelSizing.minSize(for:)` and `defaultSize(for:)`. Keep default ≥ min.
3. If the view has a wide header control, add a `compactHeaderThreshold(for:)`
   case and a compact variant in `WorkspacePanelWindowView.headerControls`.
4. Add the view to `WorkspacePanelContentView`. No `WindowGroup` edit is
   needed — the generic workspace default and frame store already cover it.

## Verification

`./scripts/gen-project.sh` then:

```
xcodebuild -project SwiftMaestro.xcodeproj -scheme SwiftMaestro \
  -configuration Debug -destination "platform=macOS" build
```

Result: `** BUILD SUCCEEDED **`. Per AGENTS.md the app was not launched; visual
confirmation is the user's step.
