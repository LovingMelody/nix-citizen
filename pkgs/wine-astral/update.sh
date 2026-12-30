#!/usr/bin/env nix-shell
#! nix-shell -i bash -p coreutils curl gnused jq nix nix-prefetch-git
# shellcheck shell=bash

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

# Stage all fetches together. Wine and its Vulkan XMLs must stay in sync.
work=$(mktemp -d .update.XXXXXXXX)
stage=OpenXR
cleanup() {
	local status=$?
	if ((status != 0)); then
		echo "[wine-astral] Failed to update $stage" >&2
	fi
	rm -rf "$work"
}
trap cleanup EXIT

pin_git() {
	stage=$1
	shift
	nix-prefetch-git --quiet "$@" >"$work/$stage.json"
	jq -se 'length == 1 and (.[0] |
		(.rev | test("^[0-9a-f]{40}$")) and (.url | length > 0) and
		(.hash | test("^sha256-[A-Za-z0-9+/]{43}=$")) and
		(.fetchSubmodules | type == "boolean"))' "$work/$stage.json" >/dev/null
}

file_hash() {
	nix store prefetch-file "$1" --json |
		jq -er '.hash | select(test("^sha256-[A-Za-z0-9+/]{43}=$"))'
}

proton=https://api.github.com/repos/ValveSoftware/Proton
rev=$(curl -fsSL "$proton/commits?sha=bleeding-edge&path=wineopenxr&per_page=1" |
	jq -er '.[0].sha | select(test("^[0-9a-f]{40}$"))')
if [[ $rev != "$(jq -r .rev openxr.json)" ]]; then
	pin_git openxr --rev "$rev" --sparse-checkout wineopenxr https://github.com/ValveSoftware/Proton.git
fi

pin_git lug-patches --no-deepClone --branch-name main https://github.com/starcitizen-lug/patches
pin_git wine-tkg-git --no-deepClone --branch-name master https://github.com/Frogging-Family/wine-tkg-git.git
wine_flags=(--fetch-submodules --no-deepClone --branch-name master)
pin_git wine "${wine_flags[@]}" https://gitlab.winehq.org/wine/wine.git
pin_git wine-staging "${wine_flags[@]}" https://gitlab.winehq.org/wine/wine-staging.git

stage=Wine
src=$(jq -er '.path | select(startswith("/"))' "$work/wine.json")
version=$(cat "$src/VERSION")
version=${version#"Wine version "}
[[ -n $version ]] || {
	echo "Missing Wine version" >&2; exit 1
}
jq --arg version "$version" '.version = $version' "$work/wine.json" >"$work/versioned"
mv "$work/versioned" "$work/wine.json"

# Staging's VERSION is diagnostic only. The source pin was validated above.
check_staging() {
	local dir staging
	dir=$(jq -er '.path | select(startswith("/"))' "$work/wine-staging.json") || return 1
	[[ -r $dir/staging/VERSION ]] || return 1
	staging=$(cat "$dir/staging/VERSION") || return 1
	staging=${staging#"Wine Staging "}
	[[ -n $staging ]] || return 1

	if [[ $version == "$staging" ]]; then
		echo "[wine-astral] Wine and Wine Staging both report $version"
	else
		echo "Warning: Wine $version and Wine Staging $staging differ" >&2
	fi
}
check_staging || echo "Warning: could not compare Wine and Wine Staging versions" >&2

stage="Vulkan XML"
vk=$(sed -nE 's/^[[:space:]]*VK_XML_VERSION[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$src/dlls/winevulkan/make_vulkan")
[[ $vk =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
	echo "Invalid Vulkan XML version" >&2; exit 1
}
if [[ $vk != "$(jq -r .version vk.json)" ]]; then
	xml=https://raw.githubusercontent.com/KhronosGroup/Vulkan-Docs/v$vk/xml
	vk_hash=$(file_hash "$xml/vk.xml")
	video_hash=$(file_hash "$xml/video.xml")
	jq -n --arg version "$vk" --arg vk_hash "$vk_hash" --arg video_hash "$video_hash" \
		'$ARGS.named' >"$work/vk.json"
fi

stage=Mono
mono=$(curl -fsSL https://api.github.com/repos/wine-mono/wine-mono/releases/latest |
	jq -er '.tag_name | select(startswith("wine-mono-"))')
if [[ $mono != "$(jq -r .version mono.json)" ]]; then
	nix store prefetch-file "https://github.com/wine-mono/wine-mono/releases/download/$mono/$mono-x86.msi" --json |
		jq -se --arg version "$mono" '
			select(length == 1) | .[0] |
			select(.hash | test("^sha256-[A-Za-z0-9+/]{43}=$")) |
			.version = $version' >"$work/mono.json"
fi

for pin in "$work"/*.json; do
	stage=${pin##*/}
	mv -f "$pin" .
done
