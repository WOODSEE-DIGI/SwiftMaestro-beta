# MaestroDB — Notion-like UI (first batch)

> Evolved in place: the same MaestroDB panel/window, same bases sidebar, same
> data. The change is the shell around the data and the views over it.

Inspired by Notion's product model (typed properties, declarative schema,
named views, agents working inside a database) and the screenshots in
`https://www.notion.com/help/category/new-to-notion`.

---

## What changed

### Database page shell

Every table now opens as a page:

- **Cover** — a colour gradient, changeable from the paintbrush button.
- **Icon** — an SF Symbol picker (click the icon).
- **Breadcrumb** — `Base › Table`.
- **Description** — editable directly under the title, saved per table.

Appearance is stored in
`~/Library/Application Support/SwiftMaestro/maestrodb-views.json`.

### Saved view bar

The old Grid/Board segmented control is replaced by a view bar:

- Eight default views: **Table**, **Board**, **Gallery**, **Calendar**, **Profile**, **List**, **Timeline**, **Chart**.
- `+` adds another view of any type; right-click a view to **Rename** or **Delete**.
- Each view remembers its own filters, sort and date field.
- Active view is persisted per table.

### New view types

- **Gallery** — a card grid with title, subtitle, select badges and key fields.
  Click a card to open the record side panel.
- **Calendar** — a month grid over any Date field; pick the field in the header.
  Click an event chip to open the record side panel.
- **Profile** — the existing LinkedIn-style record page (now a saved view).
- **List** — a compact, minimal scan list, optionally grouped and sub-grouped.
- **Timeline** — a lightweight Gantt over two Date fields (Start/End pickers in
  the header); bars open the record side panel.
- **Chart** — horizontal bars counting rows by select option, or summing a
  number field per option.

Table and Board are unchanged underneath.

### Grouping and property visibility

The view bar's grid icon groups rows by a select/text/date field, with an
optional sub-group (e.g. `Status › Party`). The eye icon toggles which
properties appear in Table, List and Gallery for that view. Both settings are
saved with the view.

### Filters

The filter button in the view bar opens a condition builder:

- Multiple conditions: field, operator, value.
- Operators: contains / does not contain / is / is not / is empty / is not
  empty / is checked / greater than / less than.
- **All** (AND) or **Any** (OR) join.
- Filters are saved into the active view and survive reloads.

### Editable record side panel

Right-click a grid row → **Open Record**, or click a Gallery/Calendar card, or
use the **Record** button in the toolbar. The side panel shows every property
using the same inline editors as the grid, so relation pickers, dates, selects,
ratings and attachments all behave identically. Changes save on commit.

Long-text fields get a **block editor**: each paragraph, heading, list item,
to-do, quote or code block has a `⋮⋮` drag handle and a "Turn into" menu. Type
`/` in a block to open the insert palette, tick to-dos directly, and use
**Save notes** to write the Markdown back to the database. Existing Markdown
notes remain valid — the editor parses and re-serialises them.

### Chart variants

The Chart view offers bars, donuts and date-based lines, counting rows by
select option, summing a number field per option, or charting dated rows.

### Computed fields

Two new field types are available in **New Field**:

- **Rollup** — count linked records from another table, sum a number field, or
  show the latest/earliest linked date. Configured with a source table, the
  relation field on that table and an aggregation.
- **Formula** — simple arithmetic (`+ - * /`) between two number fields in the
  same row.

Both are read-only and evaluated on display, so the underlying rows remain the
source of truth. They appear in the grid, the record side panel and the
profile view.

### Icons, covers and mentions

- The database icon can be an SF Symbol or one of a curated emoji set.
- Covers can be a colour gradient or a local image (Choose Image… / Remove
  Image). Paths are stored in the local view store.
- Typing `@` in a notes block opens an agent palette; selecting one inserts
  `@AgentName` as a plain-text mention.
- The icon picker is a searchable popover over SF Symbols and a broad emoji
  catalogue, not a fixed list.

### Templates, linked records and agent handoff

- Right-click a grid row → **Set as Template**; the toolbar's **Template** menu
  creates a new row from it. **Duplicate row** copies values directly.
- The record side panel shows **Linked records** from other tables (both
  directions) and lets you open them in the same panel.
- The sparkle button in the record panel builds a public-source investigation
  prompt and places it in the chat composer for review — it does not send it
  automatically.

---

## What the Notion help docs confirm

From `what-is-a-database`, `views-filters-and-sorts` and `what-is-a-block`:

- Every **row is a page** — our side panel/Profile view is the equivalent.
- A **database is itself a page** — the new cover/icon/title shell matches.
- Properties power search, filters and sorts — our filter builder now does this.
- Notion's view layouts are **Table, Board, Timeline, Calendar, List, Gallery,
  Chart**. We now have Table, Board, Gallery, Calendar and Profile; **List,
  Timeline and Chart** — all now implemented.
- Per-view settings include layout, property visibility, filter, sort, **group
  and sub-group** — all now implemented.
- A block can be **transformed** (`Turn into`) and **rearranged** with a drag
  handle, and `/` opens the content palette — now implemented in the notes editor.
- Notion also supports linked/second data sources in one database; MaestroDB's
  equivalent is relation fields plus the reverse-relation profile sections.

## What is deliberately not in this batch

- Auto-sending a record to an agent without user review
- Native drag between databases (records currently open via linked-record lists)

At this point the major Notion-style behaviours are covered; remaining work is
polish and deeper data-source linking rather than missing core interactions.

These are the natural next batch; the view store is designed to carry their
per-view settings.

---

## Notes

- The Notion developer page is mostly about their Workers/API/MCP platform.
  The parts that map to MaestroDB are: typed properties + declarative schema,
  upsert sync keyed by a primary key with a cursor (our CKAN/HIL importers),
  and agents as first-class collaborators on a record.
- All changes are local; nothing is sent to Notion or any hosted service.
