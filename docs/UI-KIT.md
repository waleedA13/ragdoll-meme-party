# UI kit

Every menu and HUD is built only from these pieces (#140), so the voting screen, the shop and any settings menu match without hand-fixing. The code is [src/client/ui/UiKit.luau](../src/client/ui/UiKit.luau); its specs are in `tests/unit/client/UiKit.spec.luau`. Need a piece that isn't here? Ask the front-end design owner (shakoifish-dotcom) to add it to the kit first, then use it.

The pieces are drawn in code (`UICorner`, `UIStroke`), not images: no textures to load on low-end phones (persona Kai), they stay sharp at any size, and the colours live in one table. Image assets are only for icons, badges and title art (vault: Design/Quality Standards, UI).

## Tokens

| Token | Value | Used for |
|---|---|---|
| `Colors.Panel` | `#191928`, 25% transparent | panels, bars, the HUD pill |
| `Colors.PanelLight` | `#3C3C5C` | secondary buttons, unselected tabs |
| `Colors.Accent` | `#FFDC5A` (HUD yellow) | the primary button, the selected tab, prices, points |
| `Colors.Danger` | `#FF5532` (knockout red-orange) | close, ELIMINATED, badges, a price you can't afford |
| `Colors.Disabled` / `Colors.DisabledText` | `#60606C` / `#B0B0BA` | a greyed-out button |
| `Colors.Text` / `Colors.Ink` | white / `#14141E` | text / text stroke and text on yellow |
| `FONT` | FredokaOne | all text |
| `RADIUS` | 0.3 scale | every rounded piece (pills use 0.5) |
| `MIN_TOUCH` | 44 px | the smallest a tappable piece can get |
| `MIN_TEXT` | 14 px | the smallest text gets |
| `OUTLINE` | 3 px | solid ink outline on every button |
| `TEXT_STROKE` | 2.5 px, bevel joins | ink stroke on text (round joins fill the holes in O and 0) |
| `LIP` | 0.17 of the height | a button's darker lip |
| `Sounds` | Click, Open, Close | Roblox's own first-party UI pack (creator Roblox, free), played on the `SoundService.UI` group |

Colours follow the vault's Signature Colour Language: yellow means "do this / reward", red-orange means "danger / out". Don't use either for anything else.

## Pieces

| Piece | Call | Notes |
|---|---|---|
| Label | `UiKit.label(name, parent, maxTextSize)` | white FredokaOne, 2.5 px bevel ink stroke, scales between 14 px and `maxTextSize` |
| Panel frame | `UiKit.panel(name, parent)` | the base of every menu and bar; add your own `UISizeConstraint` |
| Primary button | `UiKit.button(name, parent, text, "Primary", onPress)` | yellow with dark text; one per screen, the main action |
| Secondary button | `UiKit.button(name, parent, text, "Secondary", onPress)` | panel-light with white text |
| Tab | `UiKit.tab(name, parent, text, selected, onPress)`, `UiKit.setTabSelected(tab, selected)` | yellow while selected |
| Close button | `UiKit.closeButton(parent, onPress)` | red-orange "X", top-right, 44 px square; also close on gamepad B |
| Price tag | `UiKit.priceTag(parent, robux)`, `UiKit.setPriceAffordable(tag, affordable)` | yellow pill, the Robux glyph and "1,500" (`UiKit.priceText`, `UiKit.ROBUX`); can't afford: panel colour with red-orange text |
| Disabled state | `UiKit.setEnabled(button, enabled)` | grey and untappable ("already voted", sold out); restores the button's own colours, and a tab selected meanwhile comes back selected |
| Badge | `UiKit.badge(parent, text)` | small red-orange pill ("NEW", "BEST VALUE"); not tappable |
| Icon button | `UiKit.iconButton(name, parent, image, text, onPress)` | icon with a word under it, for lobby and HUD menu buttons (Shop, Spectate, Settings); always label icons. At least 64 px (`ICON_BUTTON_MIN`), or the word clips on a phone |
| Action button | `UiKit.actionButton(name, parent, glyph, color)` | round slab for an in-round action held on touch (the shove), in the action's own signature colour with an ink-stroked glyph. Centre-anchored, so a `UIScale` grows it from its centre; at least 64 px. No press handler and no Click sound: read `InputBegan` for hold-to-charge, the action plays its own sounds. The face lifts when it's hidden mid-hold or the same input ends anywhere (#167) |
| Buy button | `UiKit.priceButton(parent, robux, onPress)` | primary button with the price on it, for buying straight from a card; use the price tag in grids |
| Menu blur | `UiKit.setMenuBlur(on)` | blurs the game behind an open menu and plays the open or close whoosh; one shared effect, turn it off when the last menu closes |
| Sound | `UiKit.playSound(name)` | plays one of `UiKit.Sounds` for this player; buttons already play Click. Sound is never the only cue (persona Zoey plays muted) |

Buttons are **slabs**: a solid 3 px ink outline, and one `UIGradient` named `Slab` that lights the top of the face and steps to a darker lip at the bottom (gradients multiply, so it works on any colour and `setEnabled` keeps working). Text is padded to sit on the face. Pressing sinks the face into the lip, and `AutoButtonColor` darkens it. A disabled button loses its lip and goes flat: **flat means it can't be pressed**, so things you only read (price tags, badges) stay flat too. The construction comes from the licensed rmp-kit UI ("Ink and Candy", `third_party/rmp-kit/code/ui`, see `third_party/LICENSES.md`) and the `folk-stud-ui` skill; our colours and the kit's API stay. Buttons use `Activated` (mouse, touch and gamepad), and never shrink below 44 x 44 px. These follow Roblox's own conventions and what strong games ship (in-game screenshots in the vault's `Research/UI-UX/Game UI References 2026-12-03.md`) (close is a square red X top-right, grey means unusable, an unaffordable price is red); the research is in the vault's `Research/UI-UX/Roblox UI Conventions.md`.

## Rules for menus

- Use only these pieces and tokens. No new colours, fonts or corner sizes in a controller.
- Interactive UI goes in a `ScreenGui` with `ScreenInsets = CoreUISafeInsets`. Size with Scale plus a `UISizeConstraint`.
- Check every screen on the phone emulator (a small phone, landscape) and on PC before review.

## Built with the kit

- Spectate bar and ELIMINATED banner (`SpectateController`, #140).
- Touch shove button (`ShoveController`, #167).
- Shove key cue (`WordlessCueController`, #101): an `actionButton` with a keycap corner and `Interactable` off, as a picture of the F key or the gamepad's R2, next to a ✋ label (`Interactable` and `Active` off).
- Party shop (`ShopController`, #142): uses the kit's label, close button, price button, badge, menu blur and price text, restyled loud for the store (its colours live in `ShopController`, not here). Store menus may do this; other menus keep the kit's look.
