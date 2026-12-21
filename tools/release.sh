#!/usr/bin/env bash
#
# Ships stvis-pack and the agent skill as one GitHub release, the only place people download them from:
# tests, bumps the version (package.json, package-lock.json), packs the tool (npm pack) and the skill (pack_skill.py),
# commits "stvis-pack <version>" and tags stvis-pack-v<version> on main, pushes both, creates the release with the
# assets stvis-pack.tgz and stvis-preset.zip, then installs the tool from the latest-download URL into an empty folder
# and checks that both URLs give the bytes just uploaded.
#
# Usage: tools/release.sh [patch|minor|major]   (default patch), from main, clean and equal to origin/main
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$repo"
gh_repo=stelliosoft/stellio-visualizer-presets
latest="https://github.com/$gh_repo/releases/latest/download"
bump=${1:-patch}
dist=$(mktemp -d)

[[ $(git branch --show-current) == main ]] || { echo "release: check out main" >&2; exit 1; }
[[ -z $(git status --porcelain -- package.json package-lock.json tools skill) ]] ||
    { echo "release: commit or drop the changes first" >&2; exit 1; }
git fetch -q origin main
[[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || { echo "release: main is not origin/main" >&2; exit 1; }

[[ -d node_modules ]] || npm ci --no-audit --no-fund
npm test
for example in skill/stvis-preset/examples/*/; do
    node tools/stvis-pack/cli.mjs build "$example" -o "$dist/check.stvis" >"$dist/check.log" 2>&1 ||
        { cat "$dist/check.log" >&2; echo "release: the skill's $example does not pack" >&2; exit 1; }
done

previous=$(git describe --tags --abbrev=0 --match 'stvis-pack-v*' 2>/dev/null || true)
trap 'git checkout -q -- package.json package-lock.json' EXIT  # a failure before the commit leaves no bump behind
version=$(npm version "$bump" --no-git-tag-version | sed 's/^v//')
tag="stvis-pack-v$version"
mv "$dist/$(npm pack --silent --pack-destination "$dist")" "$dist/stvis-pack.tgz"
python3 tools/pack_skill.py "$dist/stvis-preset" "$version"
{
    echo "Install, in the folder you work in (Node 20+): \`npm install \"$latest/stvis-pack.tgz\"\`"
    echo "Agent skill: $latest/stvis-preset.zip"
    echo
    git log -40 --format='- %s' ${previous:+"$previous"..HEAD} -- tools/stvis-pack skill
} >"$dist/notes.md"

git commit -qm "stvis-pack $version" package.json package-lock.json
trap - EXIT
git tag "$tag"
git push -q origin main "$tag"
trap 'echo "release: $tag is pushed; finish it by hand: gh release create $tag (assets in $dist), then the checks below" >&2' ERR
gh release create "$tag" "$dist/stvis-pack.tgz" "$dist/stvis-preset.zip" -R "$gh_repo" --latest \
    --title "stvis-pack $version" --notes-file "$dist/notes.md"

for asset in stvis-pack.tgz stvis-preset.zip; do
    want=$(shasum -a 256 "$dist/$asset" | cut -d' ' -f1)
    for attempt in 1 2 3 4 5 6; do
        got=$(curl -fsSL "$latest/$asset" | shasum -a 256 | cut -d' ' -f1) || got=
        [[ $got == "$want" ]] && break
        sleep 10
    done
    [[ $got == "$want" ]] || { echo "release: $latest/$asset is not the uploaded $asset" >&2; exit 1; }
    echo "$asset sha256 $want"
done
(cd "$dist" && mkdir try && cd try && npm install -s --no-audit --no-fund "$latest/stvis-pack.tgz" &&
    [[ $(node -p 'require("./node_modules/stvis-pack/package.json").version') == "$version" ]] && npx stvis-pack --help >/dev/null 2>&1) ||
    { echo "release: npm install from $latest/stvis-pack.tgz failed" >&2; exit 1; }
echo "released https://github.com/$gh_repo/releases/tag/$tag"
