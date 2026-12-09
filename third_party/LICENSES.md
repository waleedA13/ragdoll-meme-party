# Third-party material

Everything under `third_party/` that we didn't make ourselves, where it came from and on what terms. Add a section here for every new licensed import (HANDOFF §1 rule 8).

## rmp-kit

- **Source:** LihFolk V2 pack, release v2.5.0 of `github.com/lihfolk-cy/v2-vault`, file `LIH.FOLK.VAULT.V2.FULL.zip`, SHA-256 `63a924b9fc03fbd3eb87c6c9183db31537f9ae1c6d43b602a48930d7bdedb3af`. Imported 2026-12-04 (#146).
- **Licence text, word for word:** [rmp-kit/LICENSE.md](rmp-kit/LICENSE.md) (code, notes, plugin) and [rmp-kit/LICENSE-assets.txt](rmp-kit/LICENSE-assets.txt) (models, materials, skies, animations). Don't edit or remove them: the licence forbids removing its notice.
- **Summary (the files above win):** free to use and modify inside our own games, commercial and paid ones included, with no credit required in the game. Assets may be uploaded to Roblox as private assets for our experiences. Not allowed: selling, sublicensing or redistributing the code or assets themselves (alone or in a kit, template or Creator Store listing with Distribute on), or presenting them as our own original work. Provided as is, without warranty.
- **Untested.** None of the kit's code has been run in Studio or in our CI. The kit's own docs say its specs were never executed. Every piece needs a full test pass when it moves into `src/`.
- **What we changed:** picked a subset (code modules, 9 animations, 46 models, 12 materials, 4 skies), renamed `LihFolk*` identifiers, files and folders to `Rmp*`, renamed one glTF material name, removed per-file credit lines (the licence files above replace them), turned the module READMEs into reference docs, removed the kit's own Rojo project files, dropped the preview videos, and wrote our own catalogues.
- **Not included:** the pack's agent plugin and hooks, Blender sources, and its `Dataset/` folder (study-only, not for games). The full asset pack isn't in this repo either: each teammate installs their own copy of the same zip to `~/LihFolk-Assets` (docs/ONBOARDING.md §5.3, #156). 100 of its notes are in the team vault (`Research/Kit-Notes/`), with the licence alongside them.
- **Source comment rule.** Every file copied from the kit into `src/`, `tests/` or `tools/` starts with one line saying where it came from, for example `-- Adapted from third_party/rmp-kit/code/systems/src/Server/Receipts.luau (licensed, see third_party/LICENSES.md)`. The PR that copies it says so too.
- **Keep this repo private.** Making it public would redistribute the kit.

## Roblox-licensed Creator Store audio

- **What:** sound effects from the Roblox Creator Store's Roblox-licensed catalogue, played by asset id. Nothing is downloaded, uploaded or kept in this repo.
- **Where they're listed:** every id is in `src/shared/Audio/SoundManifest.luau` with its own `source` line (store, uploader, name, length, who picked it, date). `SoundManifest.check` fails CI for a real id with no `source`.
- **Terms:** Roblox's audio asset rules, https://create.roblox.com/docs/audio/assets. Use inside Roblox experiences only; never redistribute the sounds as files.
- **In use (#162):** Balloon Pop 1, 2 and 3 by Pro Sound Effects (9113263454, 9113263444, 9113263649) and Fast Slide Down by APM Music (1836360707). waleedA13 OK'd them, confirmed through hatimthegoat-ui on 2026-12-09 (HANDOFF §7).
