---
name: ui-method
description: Use before changing anything a person sees in a Lagrange product (a page, a kit component, a template, the CSS). Gives the order of work, which role each element gets, and when to reach for the kit.
---

# The UI method

The product's tokens and kit decide how a role looks; this decides which role
an element gets. Names below are roles. The product's own names come from
`mix gatehouse.kit` (its kit modules, components and purposes) and from
`mix usage_rules.docs <TypeModule>` and `mix usage_rules.docs <SpacingModule>`
(its type steps and spacing ramp, tabled in their moduledocs). A product tool
keeps its chrome quiet so the person's work is the loudest thing on screen.

## Order of work

1. **Job.** Who uses the view, the one task they came for, its one primary
   action. Two primary actions is two views or a wrong job.
2. **Rank** every element from the table below. Most are rank 2 or 3.
3. **Map** each rank to a type step, an ink, a plane and an accent. Write the
   map in the change's `design.md` or the PR body when the view is new.
4. **Build** from the kit, by the ladder in "Kit first".
5. **Look.** Light and dark, 375px and 1440px. Squint: the rank-1 elements
   read first, in order. Tab through it.
6. **Gate.** The product's design lint, then `mix precommit`.

## Kit first

A page arranges; the kit draws. A page writes layout and role only (flex,
grid, gap, padding, width, a type step, an ink). The kit writes what draws:
grounds, borders, radii, shadows, rings, on-colour inks, opacity.

Before drawing anything, stop at the first rung that works:

1. A kit component as it is (`mix gatehouse.kit`).
2. A new attr or variant on the closest one.
3. A new kit component: one job in the first paragraph of its `@moduledoc`,
   documented attrs, and a render test of what a person needs (role, state,
   words), not of classes.

A page never copies a component's classes. A look repeated on three or more
pages moves into the kit; a repeated layout stack stays layout. A date or a
moment prints through `LagrangeWeb.Format.date/1` or `moment/1`.

## Rank to treatment

| Rank | Is | Type | Ink | Accent |
|---|---|---|---|---|
| 1 | what the view is about: heading, key value, primary action | heading, title | foreground | the one filled primary button |
| 2 | content and controls: names, labels, body | label, body, prose | foreground | none |
| 3 | support: metadata, counts, timestamps, hints | detail, annotation | muted | none |
| off | unavailable | as its rank | disabled | none |

- Size separates levels of structure; within a level, separate by ink and
  weight. At most three type sizes in a region.
- To lift an element, quiet its neighbours one ink step first.
- A secondary ink sits between rank 2 and 3: a supporting line still read as
  content.
- Regular and medium weight in the chrome; bold only for the number or word
  that is the whole point of a tile.
- All text takes a type step, never a raw size.
- A value whose format says what it is (email, date, price) needs no label.

## Space by context

Distance says what belongs together. Spacing comes from the ramp only.

| Context | Separates | Gap and inset |
|---|---|---|
| page | header from body, top-level regions | largest |
| section | named blocks in a region | one step down |
| group | siblings of a repeated set: rows, cards | one step down |
| control | a control's parts: icon and label, field and error | small |
| stack | lines of one item: a name over its detail | smallest, no inset |

- Space inside a group is smaller than space between groups by at least one
  row. Equal spacing everywhere reads as no structure.
- An inset is at least the gap of its own context.
- Separate with space, then a ground change, then a line, last.
- Empty states and landings breathe: wide space around one centred message.
- Prose stops near 70 characters a line; controls take the width they need.
- Heights come from the control ramp so a field, a button and a select align.

## Colour, accent and status

Grounds form a ladder (pasteboard, background, canvas, card and popover); a
surface sits one rung from its parent.

- The accent (primary button, link, selection, focus) is a budget of one per
  region. A second important action is secondary or outline; a toolbar
  action is ghost. Never accent a heading, an icon or a border for looks.
- Status colours mean status only: destructive, positive, notice,
  informative, and one for the agent's own work. Text on a status uses its
  on-colour ink; a status also carries an icon or a word.
- A decorative palette names categories (avatars, tags), never states.
- Text holds 4.5:1 on every ground; meaningful borders and focus hold 3:1.
- No raw colours and no alpha on an ink: a quieter word takes the next ink.

## Shape and depth

- Radius grows with size: small marks, then rows and fields, then cards,
  then panels and dialogs. Full round only through the kit's badge, avatar
  and button sizes. Nested corners are concentric: one step down per level.
- Depth by plane: ground for chrome, raised for an object on a ground,
  floating for menus, popovers and dialogs. A recess is a ground, not a
  shadow.
- Icons come from one set through the kit, sized by their container, one
  stroke weight per view.

## Action priority

| Priority | Variant |
|---|---|
| the view's primary action | primary (filled accent) |
| the agent's own action | the agent's status |
| a suggestion the person may take | tint |
| a second action | secondary or outline |
| toolbar, row and icon actions | ghost |
| navigation inside text | link |
| an action that destroys | destructive, behind a confirm or an undo |

- In a dialog or form footer the primary action is last, the dismiss before it.
- Labels are verbs naming the result ("Delete 3 files"), never "OK"; one
  that opens a follow-up ends with an ellipsis.
- A submit disables itself while it runs and keeps its width.

## States

Design each component in all of them:

- **empty**: what will be here, and the action that fills it;
- **loading**: a skeleton in the final layout's shape;
- **error**: what happened and what to do, beside what failed, input kept;
- **partial and overflow**: one item, many, a long name truncated with the
  full text in `title`, a missing value;
- **interaction**: hover and press, a visible focus style from the kit,
  selection through `aria-current` or `aria-selected`, disabled.

## Interaction and access

- Everything works from the keyboard; focus returns somewhere sensible after
  a dialog closes.
- Targets are at least 24px, 40px on touch.
- An icon-only button has an `aria-label`. `<button>` acts, `<a>` navigates.
- Changing or aligned numbers use tabular figures; times, sizes and money
  are formatted for the locale.
- Motion uses the product's duration and easing roles, drops to zero under
  reduced motion, and animates opacity and transform, not layout.
- Copy is sentence case, specific and short, in the person's words.

## The look checklist

- [ ] The squint test shows rank 1 first, in the intended order.
- [ ] One filled accent per region; status colours only for status.
- [ ] At most three type sizes and three inks in a region.
- [ ] Gaps grow with nesting; nothing is spaced by a border alone.
- [ ] Empty, loading, error and long-content states rendered and looked at.
- [ ] Light and dark; 375px and 1440px; keyboard only.
- [ ] The design lint and `mix precommit` are clean.
