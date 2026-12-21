# Stellio Visualizer Presets

Music visualizers for the [Stellio](https://stellio.ru) player: the source of every official preset, and `stvis-pack`, the tool that turns a preset folder into a `.stvis` file Stellio plays.

## stvis-pack

`stvis-pack` builds, previews and shares a preset from your terminal.

### Install

You need [Node](https://nodejs.org) 20 or newer, on macOS, Linux or Windows. In the folder that holds your preset:

```sh
npm install "https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-pack.tgz"
```

Then run it with `npx stvis-pack`. `npx stvis-pack --help` lists every option.

### Commands

**`preview`** plays the preset with music and shows you what it did.

```sh
npx stvis-pack preview my_preset
```

It plays 10 seconds of a song, a pause and a new track, prints how the picture reacted (to the bass, mids, highs, beats, the pause, the new cover), and saves `my_preset_sheet.png` with stills of those moments and of the pause frame by frame. `--fast` gives a quick draft while you iterate; `--clip` adds a video with sound, and `--reference my_video.mp4` plays your video's sound and puts its frames beside the preset's (both need ffmpeg).

**`live`** opens the preset in your browser and redraws it every time you save a file.

```sh
npx stvis-pack live my_preset
```

Open the address it prints in Chrome, Edge or Safari. Errors show in the terminal and on the page. Ctrl+C stops it.

**`build`** packs the folder into a `.stvis` file.

```sh
npx stvis-pack build my_preset -o my_preset.stvis
```

Without `-o`, the file is named after the preset's `id`. Errors name your file and line, for example `shaders/main.frag.glsl:12:0: error: 'foo' : undeclared identifier`.

**`share`** publishes the preset on stellio.ru and prints a link.

```sh
npx stvis-pack share my_preset
```

Anyone can open the link for 14 days; on a phone with Stellio it imports the preset. Sharing the same preset again keeps the same link. The title and author come from `manifest.json`; `--title` and `--author` override them.

### Good to know

- `preview` and `live` download Stellio's visualizer engine from stellio.ru once and keep it in `~/.cache/stvis-pack` (compiled shaders too, so an unchanged shader is not compiled again). Only `share` uploads your preset. Behind a proxy, set `HTTPS_PROXY`.
- A preset with C code (`update.c`) needs a C compiler: `stvis-pack` downloads one (about 100 MB) the first time.
- Every `.stvis` carries its own source folder under `src/`, so you can open any preset and change a copy.

## What a preset is

A preset is a folder:

```text
my_preset/
├── manifest.json   what the preset is: name, inputs, settings, render passes
├── shaders/        GLSL shaders that draw it
├── assets/         optional PNG or JPEG images
└── update.c        optional C code that runs each frame
```

`stvis-pack` compiles the shaders for every GPU Stellio runs on, so one `.stvis` plays on Android, iOS and Mac.

## Making a preset

- **[Studio](https://stellio.ru/visualizer/studio/)**: make and edit presets in your browser, with live preview. Open any preset, start from a template, or download the folder to keep working with `stvis-pack`.
- **[Agent skill](https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-preset.zip)**: give it to your AI coding agent and ask for the visualizer you want. Its source: [`skill/stvis-preset/`](skill/stvis-preset/).
- **[Format reference](https://stellio.ru/visualizer)**: every manifest field, shader input and limit.

## How presets get into Stellio

- Stellio ships with a few presets built in and gets the rest from the stellio.ru catalog, each downloaded the first time it is used.
- Presets are grouped in packs. A pack travels as one `.stvispack` file; a single preset as a `.stvis` file.
- You can import either file in the app, or open a `share` link.

## This repository

- `presets/<pack>/<preset>/`: the official presets, one folder each. Copy one to start your own.
- `skill/stvis-preset/`: the agent skill's source.
- The tool and the skill download from [GitHub releases](https://github.com/stelliosoft/stellio-visualizer-presets/releases); `tools/release.sh` makes one.
- `tools/stvis-pack/`: the tool's source. `npm test` packs every preset and checks the output against `tools/stvis-pack/test/expected.json`; after an intended change, run `UPDATE_EXPECTED=1 npm test`.
