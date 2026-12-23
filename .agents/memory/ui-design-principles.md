---
name: UI design principles
description: Rules the user asked to follow for every screen, from the three design books they supplied.
---

The user supplied "The UI/UX Playbook", "Practical UI" and "Refactoring UI" and asked that Scoutly screens follow them. In short:

- Hierarchy: the value or name stands out by size and weight; supporting text is smaller and quieter. Drop labels that the value already explains.
- Contrast: 4.5:1 for small text, 3:1 for large text and field borders. Text on a photo always sits on a dark overlay. Never signal with colour alone.
- Tap targets are at least 48 px, with 8 px or more between them; main actions sit within thumb reach.
- Text: body 15 px or larger with 1.5 line height, headings bold with a tighter line height, no pure black, long text aligned to the start.
- Spacing comes from 4, 8, 16, 24, 32, 48; related items sit closer together than unrelated ones.
- An empty, not-found or error state says what happened and offers the next step as a button.
- One primary button per screen; icons are paired with a text label; button text names the action.
- Reduce distractions: movement is slow, stops on touch and respects the reduced-motion setting.
- Reuse `lib/global_widgets/ui` before adding a new component.

- No text under 12 px (the seat map and PDF tickets are the exceptions).
- Dark mode: never use raw `AppColors.primary` / `textSecondary` / `accent*` for text or icons on a card. Use `context.uiPrimary`, `uiMuted`, `uiInk`, `uiDanger`, `uiSuccess`, `uiWarning`, or `context.uiAccent(color)` for a category colour; `AppColors.primary` is for filled backgrounds under white text.
- Empty and error states use `AppEmptyState`; filter rows use `AppChip` (it already has a 48 px target).

**How to apply:** use these rules within the existing Scoutly colours and identity. A screenshot supplied by the user for a screen still wins over them.
