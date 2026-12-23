# stellio-visualizer-presets

Public repo: the official `.stvis` presets (`presets/`), `stvis-pack` (`tools/stvis-pack/`, the npm package of
`package.json`) and the agent skill `stvis-preset` (`skill/stvis-preset/`). People read `README.md`.

## Releases

- People and their agents get the tool and the skill from this repo's GitHub releases only:
  `https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-pack.tgz` and
  `.../stvis-preset.zip`. Every install line (README, the skill, stellio.ru) names these URLs; stellio.ru's old
  `/visualizer/studio/stvis-pack.tgz` and `/visualizer/studio/skill/stvis-preset.zip` redirect to them.
- A change landed under `tools/stvis-pack/` (what the tgz holds: `files` in `package.json`) or `skill/stvis-preset/`
  ships as a new release in the same task: `tools/release.sh [patch|minor|major]` from main once the change is pushed
  (bumps, tests, packs, tags `stvis-pack-v<version>`, uploads both assets, checks the latest URLs install). A preset
  change alone needs no release.
- `skill/stvis-preset/` is the skill's one source. stellio's Studio bundle reads it from here
  (`tools/pack_skill.py`, run by stellio's `player/feature/visualizer_stvis/scripts/build_web_preview.sh`), and its
  examples must pack with the tool of the same commit.

## Presets list

`PRESETS.md` is the one list of the presets: a preset folder added, moved or removed changes its entry in the same
commit (`` - `pack/id` **Name**: what it shows. Learn: what its source teaches ``). The skill names no preset of
`presets/`; it points at `PRESETS.md`. `npm test` fails on either drift.

## Review

The owner judges a changed preset by a direct stellio.ru link that plays it live, never a rendered video: stellio's
`scripts/stellioru/stellio-admin.ts presets review <file.stvis>` prints it (stellio's skill `stellio-admin`).

## Checks

`npm test` packs every preset against `tools/stvis-pack/test/expected.json` (`UPDATE_EXPECTED=1 npm test` after an
intended change). `tools/stvis-pack/include/stvis_abi.h` is stellio's engine header byte for byte (stellio's
`build_bundle.sh` refuses a difference).
