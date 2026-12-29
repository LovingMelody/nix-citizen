#!/usr/bin/env nix-shell
#! nix-shell -i bash -p curl jaq
set -euo pipefail
INFO="pkgs/lug-wine-experimental-bin/sources.json"

# LUG's release workflow sets `make_latest: false`, so releases/latest can lag behind.
# Take the newest release that has the plain build uploaded, along with whichever variants it has.
release="$(curl -fsSL https://api.github.com/repos/starcitizen-lug/lug-wine-experimental/releases | jaq -c '
	map(
		select((.draft or .prerelease) | not)
		| .tag_name as $version
		| {
			version: $version,
			published_at,
			variants: (
				[
					.assets[]
					| .browser_download_url as $url
					| ("tkg-experimental", "tkg-staging-experimental", "tkg-experimental-wayland", "tkg-staging-experimental-wayland")
					| select("lug-wine-\(.)-git-\($version).tar.gz" == ($url | split("/") | last))
					| {key: ., value: {url: $url}}
				]
				| from_entries
			)
		}
		| select(.variants["tkg-experimental"])
	)
	| max_by(.published_at)
	| {version, variants}
')"

if [ "$(jaq -r .version <<<"$release")" == "null" ]; then
	echo "lug-wine-experimental-bin: no release with downloads found" >&2
	exit 1
fi

# Compare the URLs too, variants can be uploaded after the release is made
[ "$(jaq -cS '[.version, (.variants | map_values(.url))]' <<<"$release")" == "$(jaq -cS '[.version, (.variants | map_values(.url))]' "$INFO")" ] && exit 0

for variant in $(jaq -r '.variants | keys[]' <<<"$release"); do
	url="$(jaq -r --arg v "$variant" '.variants[$v].url' <<<"$release")"
	hash="$(nix store prefetch-file "$url" --unpack --json | jaq -r .hash)"
	release="$(jaq -c --arg v "$variant" --arg hash "$hash" '.variants[$v].hash = $hash' <<<"$release")"
done
jaq . <<<"$release" >"$INFO"
