# UI kit

Every menu and HUD is built only from these pieces (#140), so the voting screen, the shop and any settings menu match without hand-fixing. The code is [src/client/ui/UiKit.luau](../src/client/ui/UiKit.luau); its specs are in `tests/unit/client/UiKit.spec.luau`. Need a piece that isn't here? Ask the front-end design owner (shakoifish-dotcom) to add it to the kit first, then use it.

The pieces are drawn in code (`UICorner`, `UIStroke`), not images: no textures to load on low-end phones (persona Kai), they stay sharp at any size, and the colours live in one table. Image assets are only for icons, badges and title art (vault: Design/Quality Standards, UI).

## Tokens

| Token | Value | Used for |
|---|---|---|
| `Colors.Panel` | `#191928`, 25% transparent | panels, bars, the HUD pill |
| `Colors.PanelLight` | `#3C3C5C` | secondary buttons, unselected tabs |
| `Colors.Accent` | `#FFDC5A` (HUD yellow) | the primary button, the selected tab, prices, points |
| `Colors.Danger` | `#FF5532` (knockout red-orange) | close, ELIMINATED, badges |
| `Colors.Text` / `Colors.Ink` | white / `#14141E` | text / text stroke and text on yellow |
| `FONT` | FredokaOne | all text |
| `RADIUS` | 0.3 scale | every rounded piece (pills use 0.5) |
| `MIN_TOUCH` | 44 px | the smallest a tappable piece can get |
| `MIN_TEXT` | 14 px | the smallest text gets |

Colours follow the vault's Signature Colour Language: yellow means "do this / reward", red-orange means "danger / out". Don't use either for anything else.

## Pieces

| Piece | Call | Notes |
|---|---|---|
| Label | `UiKit.label(name, parent, maxTextSize)` | white FredokaOne, dark stroke, scales between 14 px and `maxTextSize` |
| Panel frame | `UiKit.panel(name, parent)` | the base of every menu and bar; add your own `UISizeConstraint` |
| Primary button | `UiKit.button(name, parent, text, "Primary", onPress)` | yellow with dark text; one per screen, the main action |
| Secondary button | `UiKit.button(name, parent, text, "Secondary", onPress)` | panel-light with white text |
| Tab | `UiKit.tab(name, parent, text, selected, onPress)`, `UiKit.setTabSelected(tab, selected)` | yellow while selected |
| Close button | `UiKit.closeButton(parent, onPress)` | red-orange "X", top-right, 44 px square; also close on gamepad B |
| Price tag | `UiKit.priceTag(parent, robux)` | yellow pill, "R$ 1,500" (`UiKit.priceText`) |
| Badge | `UiKit.badge(parent, text)` | small red-orange pill ("NEW", "BEST VALUE"); not tappable |

Buttons get their pressed and hover state from `AutoButtonColor`, use `Activated` (mouse, touch and gamepad), and never shrink below 44 x 44 px.

## Rules for menus

- Use only these pieces and tokens. No new colours, fonts or corner sizes in a controller.
- Interactive UI goes in a `ScreenGui` with `ScreenInsets = CoreUISafeInsets`. Size with Scale plus a `UISizeConstraint`.
- Check every screen on the phone emulator (a small phone, landscape) and on PC before review.

## Built with the kit

- Spectate bar and ELIMINATED banner (`SpectateController`, #140).
