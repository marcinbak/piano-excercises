# Design System

Visual and interaction contract for `piano_exercises` (**Midnight Conservatory**). Flutter token files in [lib/shared/theme/](../lib/shared/theme/theme.dart) and [lib/app/theme/app_theme.dart](../lib/app/theme/app_theme.dart) mirror these values; `docs/DESIGN.md` is the source of truth.

## Aesthetic Direction

- **Posture:** Midnight Conservatory — warm espresso-obsidian dark-first practice stand with champagne-gold accents and illuminated warm-ivory grand-staff engraving.
- **Density & tone:** Balanced (`8dp` rhythm); warm, tactile, alive, focused on the score rather than dashboard boxes.
- **Product fit:** Minimizes screen glare next to a physical piano during evening practice while keeping SMuFL notation ultra-legible, replacing static KPI boxes with inline momentum (streak flame, accuracy ring, mastery bar) and tactile hit feedback.

## Typography Scale

Apply `FontFeature.tabularFigures()` (`tabular-nums`) on accuracy, streak, reaction time, measure counters, and tempo values so numbers never jitter horizontally.

| Role | Family | Size | Weight | Line-height | Tracking | Rules |
|---|---|---|---|---|---|---|
| Display | Editorial Serif (`Georgia` / `New York` / `serif`) | `24sp` | `600` | `1.2` | `-0.2px` | Screen & piece titles; max 2 lines with ellipsis |
| Heading | Editorial Serif (`Georgia` / `New York` / `serif`) | `18sp` | `600` | `1.25` | `-0.1px` | Section & stage headers; single line on AppBar |
| Body | Platform Humanist Sans (`SF Pro` / `Roboto`) | `15sp` | `400` | `1.45` | `0px` | Feedback text, dialogs, subtitles; max 68ch |
| Label / Meta | Platform Humanist Sans (`SF Pro` / `Roboto`) | `12sp` | `600` | `1.3` | `+0.2px` | Chips, tabs, badges, KPI labels; `tabular-nums` when numeric |
| Mono / Metric | Platform Mono (`SF Mono` / `Roboto Mono`) | `14sp` | `600` | `1.2` | `0px` | `tabular-nums`; measure counters (`M.3/35`), pitch (`C4`), speed (`85%`) |
| Notation | `Bravura` (bundled SMuFL) | Dynamic | `400` | `1.0` | `0px` | Grand staff engraving & editor rhythm/accidental buttons |

## Semantic Color Tokens

Every foreground/background pair is mathematically verified against WCAG AA (`>=4.5:1` body text, `>=3:1` UI controls) and AAA (`>=7:1` primary text). Dark mode is the default (`ThemeMode.dark`).

| Token | Dark (Default) | Light | Usage role | Contrast min |
|---|---|---|---|---|
| `bg.canvas` | `#110E0B` | `#EFEAE0` | Root viewport background | — |
| `bg.surface` | `#231E19` | `#FFFDFA` | Cards, floating docks, sheets | `>=1.15:1` vs canvas (`1.16` / `1.18`) |
| `bg.elevated` | `#2C251E` | `#F7F3EA` | Active pills, modal inputs, nested rows | `>=1.08:1` vs surface |
| `bg.score` | `#181410` | `#FFFDFA` | Grand-staff notation canvas | `>=14:1` with `notation.ink` |
| `text.primary` | `#F5EFE4` | `#1C1814` | Primary headings and body copy | `>=7.0:1` AAA (`14.4` / `17.4`) |
| `text.muted` | `#B9AFA1` | `#59524A` | Secondary metadata, composer, hints | `>=4.5:1` on surface (`7.6` / `7.6`) |
| `border.subtle` | `#7F7466` | `#8B8073` | Control outlines, input rest borders | `>=3.0:1` on surface (`3.6` / `3.8`) |
| `accent.primary` | `#E6B566` | `#8A5A12` | Primary actions, active tab, playhead, streak | `>=4.5:1` with `on.accent` (`9.9` / `5.9`) |
| `on.accent` | `#17120B` | `#FFFFFF` | Text and icons on `accent.primary` | `>=4.5:1` on `accent.primary` |
| `status.success` | `#4ADE80` | `#166534` | Clean note hit, MIDI connected dot | `>=4.5:1` on surface (`9.5` / `7.0`) |
| `status.error` | `#F87171` | `#B91C1C` | Wrong note overlay, destructive actions | `>=4.5:1` on surface (`6.0` / `6.4`) |
| `status.warning` | `#FBBF24` | `#9A5B08` | Unsaved draft indicator, caution banners | `>=4.5:1` on surface (`10.1` / `5.3`) |
| `notation.ink` | `#F6F0E4` | `#1A1612` | SMuFL clefs, noteheads, stems, beams | `>=12:1` on `bg.score` (`16.1` / `17.7`) |
| `notation.staffLine` | `#8A7F70` | `#70685E` | 5-line staves, barlines, ledger guides | `>=3.0:1` on `bg.score` (`4.7` / `5.4`) |

## Spacing, Grid, Radii, Elevation & Viewports

- **Base unit & scale:** `4dp` base; rhythm `4, 8, 12, 16, 20, 24, 32, 48dp`.
- **Container & grid:** `16dp` outer horizontal padding on phones, `24dp` on tablets; `12dp` gap between vertical sections; single-column hero score layout (`>=55%` vertical height on practice/drill screens).
- **Border radii:** `16dp` primary cards & floating docks, `12dp` secondary containers & inputs, `8dp` buttons, `999dp` pill chips/status badges/transport Play button. Nested inner radius = outer radius minus padding (`min 8dp`).
- **Elevation tiers:** Tier 0 flat canvas (`0dp`), Tier 1 surfaces with `1dp` warm hairline border (`border.subtle` at `28%` opacity for decorative dividers, `100%` for interactive inputs), Tier 2 floating transport/nav pills (`elevation: 4` with warm dark scrim).
- **Viewports & safe areas:** Breakpoints at `375dp` (compact phone), `600dp` (`NavigationBar` -> `NavigationRail`), `900dp` (wide tablet). Always wrap top/bottom chrome and fullscreen rotated scores in `SafeArea`.

## Component & Interaction Rules

- **Minimum targets:** `48x48dp` mobile touch targets (never shrink AppBar buttons below `48dp`), `36x36dp` desktop pointer controls.
- **Keyboard focus:** Visible `2dp` `accent.primary` focus ring (`2dp` offset) on every focusable control.
- **Motion & reduced motion:** Functional transitions `140–220ms` `Curves.easeOutCubic`; micro-feedback (hit halo pulse `260ms`, playhead slide `200ms`). Disable glow pulses, halos, and spring motion when `MediaQuery.disableAnimationsOf(context)` is true.
- **Required component states (all 7):** Every interactive component and screen defines:
  - `default` — resting token fill + crisp hairline border.
  - `hover/pressed` — `accent.primary` at `12%` overlay + subtle `0.97` scale on tactile pills.
  - `focus` — `2dp` `accent.primary` ring.
  - `disabled` — `38%` foreground opacity, `0` elevation, non-interactive hit test.
  - `loading` — reserved-height skeleton or inline `LinearProgressIndicator` (never collapsing layout).
  - `empty` — centered musical icon, one-sentence guidance, and single primary CTA (`Import Score` / `Connect MIDI`).
  - `error` — `status.error` tinted surface (`12%` opacity), `1dp` `status.error` border, clear message, and `Retry` / `Dismiss` action.

## Forbidden UI Patterns

Reject these during mockup exploration and live UI audits:

1. Unrequested decorative gradients, neon glows, or glassmorphism blur layers.
2. Hardcoded hex colors or raw pixel/dp spacing values outside the semantic token layer.
3. Generic AI card-grid filler or placeholder marketing chrome unrelated to the core task.
4. Nested vertical scroll containers competing on the same axis.
5. Icon-only interactive controls without accessible labels (`Semantics` / `tooltip`).
6. Unreserved async content dimensions causing layout shift (CLS) during loading.

## Decisions

- **2026-12-13:** Selected **Concept 1 — Midnight Conservatory** (dark-first warm espresso-obsidian + champagne-gold + editorial serif headings + warm ivory notation) over cool indigo-slate and cream-paper-in-dark alternatives.
- **2026-12-13:** Approved restrained functional "glitter" micro-accents: radial champagne spotlight (`8%` alpha) behind the hero grand staff, soft emerald hit halo (`22%` alpha) on clean note hits, and illuminated champagne playhead/mini-piano key glow. All decorative glow pulses disable automatically when `disableAnimations` is active.
- **2026-12-13:** Placed shared tokens in `lib/shared/theme/` (accessible to all features without violating `architecture.md`) and `ThemeData` composition in `lib/app/theme/app_theme.dart`.
