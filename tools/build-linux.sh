#!/usr/bin/env bash
# Native Linux build with an optional private dependency prefix. No package-manager
# changes are needed. System compilers, libc and graphics/audio drivers stay native.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cache=${VNIKO_LINUX_CACHE:-${VNIKO_PSP_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/vniko-psp}}
die() { printf 'vniko-linux: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null || die "missing host tool: $1"; }
for c in realpath pkg-config make cc; do need "$c"; done
[[ $# == 1 ]] || die 'specify the path to the original game data'
game=$(realpath -e -- "$1") || die 'game not found; use make linux GAME_DIR=/path/to/game'
[[ -r "$game/gamedata/maps/map2.tmx" && -d "$game/content" ]] ||
    die 'GAME_DIR must contain original OneShot WME content/ and gamedata/'
mkdir -p -- "$cache"
cache=$(realpath -- "$cache")
work=$(mktemp -d "${TMPDIR:-/tmp}/vniko-linux.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
source "$root/tools/build-v.sh"
bootstrap_v

deps=("sdl2 >= 2.0.18" openal sndfile libarchive libwebpdemux bdw-gc)
if [[ ${VNIKO_FORCE_LOCAL_LINUX_DEPS:-0} == 1 ]] || ! pkg-config --exists "${deps[@]}"; then
    for c in git cmake c++ flock; do need "$c"; done
    local_prefix="$cache/linux-deps-v2-$(uname -m)"
    exec 9>"$cache/.linux-deps-v2.lock"
    flock 9
    export PKG_CONFIG_PATH="$local_prefix/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    export CMAKE_PREFIX_PATH="$local_prefix${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}"
    export C_INCLUDE_PATH="$local_prefix/include${C_INCLUDE_PATH:+:$C_INCLUDE_PATH}"
    export LIBRARY_PATH="$local_prefix/lib${LIBRARY_PATH:+:$LIBRARY_PATH}"
    export LD_LIBRARY_PATH="$local_prefix/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    if [[ ! -f "$local_prefix/.ready" ]]; then
        # Install to a clean prefix and mark it usable only after building all
        # dependencies. Commits from upstream release tags are checked before use.
        build() {
            local repo=$1 tag=$2 rev=$3; shift 3
            local src="$work/${repo##*/}"
            git clone --quiet --depth 1 --branch "$tag" "https://github.com/$repo.git" "$src"
            [[ "$(git -C "$src" rev-parse HEAD)" == "$rev" ]] || die "unexpected upstream revision: $repo $tag"
            cmake -S "$src" -B "$src/build" -DCMAKE_BUILD_TYPE=Release \
                -DCMAKE_INSTALL_PREFIX="$local_prefix" -DCMAKE_INSTALL_LIBDIR=lib \
                -DCMAKE_INSTALL_RPATH="$local_prefix/lib" -DCMAKE_POLICY_VERSION_MINIMUM=3.10 \
                -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF "$@"
            cmake --build "$src/build" --parallel "${JOBS:-4}"
            cmake --install "$src/build"
        }
        build xiph/ogg v1.3.6 be05b13e98b048f0b5a0f5fa8ce514d56db5f822
        build xiph/vorbis v1.3.7 0657aee69dec8508a0011f47f3b69d7538e9d262
        # libsndfile 1.2.2's Xiph build needs all three codec libraries,
        # even though OneShot uses only Vorbis and WAV.
        build xiph/flac 1.4.3 28e4f0528c76b296c561e922ba67d43751990599 \
            -DINSTALL_MANPAGES=OFF -DBUILD_CXXLIBS=OFF -DBUILD_PROGRAMS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_TESTING=OFF
        build xiph/opus v1.5.2 ddbe48383984d56acd9e1ab6a090c54ca6b735a6 \
            -DOPUS_BUILD_TESTING=OFF -DOPUS_BUILD_PROGRAMS=OFF
        build libsndfile/libsndfile 1.2.2 72f6af15e8f85157bd622ed45b979025828b7001 \
            -DBUILD_PROGRAMS=OFF -DBUILD_EXAMPLES=OFF -DENABLE_MPEG=OFF
        build webmproject/libwebp v1.5.0 a4d7a715337ded4451fec90ff8ce79728e04126c \
            -DWEBP_BUILD_ANIM_UTILS=OFF -DWEBP_BUILD_CWEBP=OFF -DWEBP_BUILD_DWEBP=OFF \
            -DWEBP_BUILD_GIF2WEBP=OFF -DWEBP_BUILD_IMG2WEBP=OFF -DWEBP_BUILD_VWEBP=OFF \
            -DWEBP_BUILD_WEBPINFO=OFF -DWEBP_BUILD_WEBPMUX=OFF -DWEBP_BUILD_EXTRAS=OFF
        build libarchive/libarchive v3.8.2 7f53fce04e4e672230f4eb80b219af17975e4f83 \
            -DENABLE_TEST=OFF -DENABLE_TAR=OFF -DENABLE_CPIO=OFF -DENABLE_CAT=OFF
        build bdwgc/bdwgc v8.2.10 2955e33aba7467d4777aa985637620f909cc2a14
        build libsdl-org/SDL release-2.32.10 5d249570393f7a37e037abf22cd6012a4cc56a71 -DSDL_STATIC=OFF
        build kcat/openal-soft 1.24.3 dc7d7054a5b4f3bec1dc23a42fd616a0847af948 \
            -DALSOFT_EXAMPLES=OFF -DALSOFT_UTILS=OFF -DALSOFT_TESTS=OFF
        pkg-config --exists "${deps[@]}" || die 'private dependency installation is incomplete'
        touch "$local_prefix/.ready"
    fi
    flock -u 9
    export VNIKO_LOCAL_RPATH="-Wl,-rpath,$local_prefix/lib"
fi

make -C "$root" _linux-native "V=$v" "CORE_CHECK=$work/oneshot-core-check"
# V expects assets under ./game when it runs. Offer a run directory outside the
# source tree when GAME_DIR points elsewhere, without changing source assets.
if [[ ! -e "$root/game" && ! -L "$root/game" ]]; then
    ln -s -- "$game" "$root/game"
elif [[ "$(realpath -e -- "$root/game" || true)" != "$game" ]]; then
    printf 'Built %s/oneshot-linux; run with a working directory containing this game/ tree: %s\n' "$root" "$game"
fi
printf 'Linux: %s/oneshot-linux\n' "$root"
