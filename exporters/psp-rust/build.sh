#!/usr/bin/env bash
# No sudo: exported game path is read-only and tools are cached per user.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
cache=${VNIKO_PSP_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/vniko-psp}
game=''
out="$root/exporters/psp-rust/dist"
math=0
low=0
check=0
prepare=0
profile=0
factory_bench=0
forge_clut8=0
clarity=0
edition=Clarity
cso=0
export V_C_ERROR_BUG_REPORT_DISABLED=1

die() { printf 'vniko-psp: %s\n' "$*" >&2; exit 1; }
usage() {
  printf '%s\n' 'Usage: build.sh --game PATH [--output DIR] [--cso] [--check] [--32mb] [--forge-clut8] [--experimental-math|--clarity|--silver|--sprint] [--profile|--factory-bench]' \
    '       build.sh --prepare-tools [--experimental-math]' \
    'Default builds the C/V reference exporter; --experimental-math enables Rust render math.' \
    '--clarity builds an isolated ISO with Rust math, glyphs, events and --forge-clut8.' \
    '--silver adds reserved CG memory, fog caching, alpha coverage and adaptive VFPU copies to Clarity.' \
    '--sprint adds Rust tile lookup and leaner map and actor submission to Silver.' \
    '--forge-clut8 uses PSP_FORGE_CHECKOUT or downloads the pinned PSP-Forge texture cooker.' \
    '--cso keeps CISO v1 for Clarity/Silver/Sprint instead of their default ISO.' \
    '--profile enables in-game profiling; --factory-bench runs the two Barrens factory entrances automatically.' \
    'Existing tools can be selected with PSPDEV, V, MAXCSO; cache via VNIKO_PSP_CACHE.'
}
while (($#)); do
    case "$1" in
      --game|--output)
        (($# >= 2)) || die "$1 requires a path"
        if [[ "$1" == --game ]]; then game=$2; else out=$2; fi
        shift 2 ;;
      --experimental-math) math=1; shift ;;
      --clarity|--silver|--sprint)
        [[ $clarity == 0 ]] || die 'select one ISO edition'
        if [[ $1 == --silver ]]; then edition=Silver; fi
        if [[ $1 == --sprint ]]; then edition=Sprint; fi
        clarity=1; math=1; forge_clut8=1; shift ;;
      --32mb) low=1; shift ;;
      --forge-clut8) forge_clut8=1; shift ;;
      --cso) cso=1; shift ;;
      --check) check=1; shift ;;
      --profile) profile=1; shift ;;
      --factory-bench) profile=1; factory_bench=1; shift ;;
      --prepare-tools) prepare=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die "unknown argument: $1" ;;
    esac
done
[[ "$(uname -s):$(uname -m)" == Linux:x86_64 ]] || die 'automatic setup supports Linux x86_64 only'
if [[ $prepare == 0 ]]; then
    [[ -n "$game" ]] || die 'pass --game /absolute/path/to/game'
    game=$(realpath -e -- "$game") || die 'game directory not found'
    for f in content/intro/walm.webp content/intro/walm.wav gamedata/maps/map2.tmx gamedata/music/Phosphor_dark.ogg; do
        [[ -r "$game/$f" ]] || die "missing game asset: $game/$f"
    done
    out=$(realpath -m -- "$out")
fi
need() { command -v "$1" >/dev/null || die "missing host tool: $1"; }
for c in realpath mktemp make; do need "$c"; done
mkdir -p -- "$cache"
cache=$(realpath -- "$cache")
work=$(mktemp -d "${TMPDIR:-/tmp}/vniko-psp.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
fetch() {
    need curl; need sha256sum
    curl -fsSL --retry 2 "$1" -o "$3"
    printf '%s  %s\n' "$2" "$3" | sha256sum --check --status || die "checksum mismatch: $1"
}
clone_at() {
    need git
    git clone --quiet --depth 1 --branch "$2" "$1" "$4"
    [[ "$(git -C "$4" rev-parse HEAD)" == "$3" ]] || die "unexpected source revision: $1"
}
pspdev=${PSPDEV:-$cache/pspdev-v20261203}
maxcso=${MAXCSO:-$cache/maxcso-v1.13.0}
if [[ -z "${PSPDEV:-}" && ! -x "$pspdev/bin/psp-gcc" ]] && command -v psp-gcc >/dev/null; then
    pspdev=$(dirname "$(dirname "$(realpath -- "$(command -v psp-gcc)")")")
fi
if [[ -z "${MAXCSO:-}" && ! -x "$maxcso" ]] && command -v maxcso >/dev/null; then
    maxcso=$(command -v maxcso)
fi
if [[ ! -x "$pspdev/bin/psp-gcc" ]]; then
    [[ -z "${PSPDEV:-}" ]] || die "PSPDEV does not contain bin/psp-gcc: $pspdev"
    need tar
    fetch https://github.com/pspdev/pspdev/releases/download/v20261203/pspdev-debian-latest.tar.gz \
      63ace3d6269e5ab213dcb787237f4904ffc01a91c5dbedbc83cf616cf4ec892b "$work/pspdev.tar.gz"
    tar -xzf "$work/pspdev.tar.gz" -C "$work"
    mv -T -- "$work/pspdev" "$pspdev"
fi
# Shared with make linux, including the verified download/cache.
source "$root/tools/build-v.sh"
bootstrap_v
if ! command -v "$maxcso" >/dev/null; then
    [[ -z "${MAXCSO:-}" ]] || die "maxcso executable not found: $maxcso"
    for c in cc c++ cmake; do need "$c"; done
    printf '#include <zlib.h>\nint main(void){return zlibVersion()==0;}\n' | cc -x c - -lz -o "$work/zlib-check" || die 'install zlib development headers and library'
    clone_at https://github.com/libuv/libuv.git v1.51.0 5152db2cbfeb5582e9c27c5ea1dba2cd9e10759b "$work/libuv"
    clone_at https://github.com/lz4/lz4.git v1.10.0 ebb370ca83af193212df4dcbadcc5d87bc0de2f0 "$work/lz4"
    clone_at https://github.com/unknownbrackets/maxcso.git v1.13.0 80e6e8349814dd5c96e6504140d09afd4ecde1fe "$work/maxcso"
    jobs=${JOBS:-4}
    cmake -S "$work/libuv" -B "$work/libuv/build" -DBUILD_TESTING=OFF -DLIBUV_BUILD_SHARED=OFF
    cmake --build "$work/libuv/build" -j "$jobs"
    make -C "$work/lz4/lib" -j "$jobs" liblz4.a
    C_INCLUDE_PATH="$work/libuv/include:$work/lz4/lib${C_INCLUDE_PATH:+:$C_INCLUDE_PATH}" \
    CPLUS_INCLUDE_PATH="$work/libuv/include:$work/lz4/lib${CPLUS_INCLUDE_PATH:+:$CPLUS_INCLUDE_PATH}" \
    LIBRARY_PATH="$work/libuv/build:$work/lz4/lib${LIBRARY_PATH:+:$LIBRARY_PATH}" \
      make -C "$work/maxcso" -j "$jobs"
    install -m 755 "$work/maxcso/maxcso" "$maxcso"
fi
pspdev=$(realpath -- "$pspdev")
v=$(realpath -- "$(command -v "$v")")
maxcso=$(realpath -- "$(command -v "$maxcso")")
export PSPDEV="$pspdev" PATH="$pspdev/bin:$PATH"
command -v psp-config >/dev/null && psp-gcc --version >/dev/null || die 'PSPDEV cannot run on this system'
"$v" version
"$maxcso" --help >"$work/maxcso-help" 2>&1 || true
grep -qi 'maxcso' "$work/maxcso-help" || die 'maxcso cannot run on this system'
nightly=nightly-2026-12-11
if [[ $math == 1 ]]; then
    # Isolate both Rustup and Cargo from the system toolchain and user config.
    export CARGO_HOME="$cache/rust/cargo" RUSTUP_HOME="$cache/rust/rustup"
    if [[ ! -x "$CARGO_HOME/bin/rustup" ]]; then
        fetch https://static.rust-lang.org/rustup/archive/1.29.3/x86_64-unknown-linux-gnu/rustup-init \
          b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55 "$work/rustup-init"
        chmod +x "$work/rustup-init"
        RUSTUP_INIT_SKIP_PATH_CHECK=yes "$work/rustup-init" -y \
          --no-modify-path --default-toolchain none --profile minimal
    fi
    export PATH="$CARGO_HOME/bin:$PATH"
    rustup_bin="$CARGO_HOME/bin/rustup"
    sysroot=$("$rustup_bin" run "$nightly" rustc --print sysroot 2>/dev/null || true)
    if [[ -z "$sysroot" || ! -f "$sysroot/lib/rustlib/src/rust/library/core/Cargo.toml" ]]; then
        "$rustup_bin" toolchain install "$nightly" --profile minimal --component rust-src --no-self-update
    fi
fi
if [[ $prepare == 1 ]]; then
    printf 'PSPDEV=%s\nV=%s\nMAXCSO=%s\n' "$pspdev" "$v" "$maxcso"
    if [[ $math == 1 ]]; then printf 'RUSTUP=%s\nNIGHTLY=%s\n' "$rustup_bin" "$nightly"; fi
    exit 0
fi
need python3
python=${PYTHON:-python3}
need "$python"
ffmpeg=${FFMPEG:-ffmpeg}
wheel_setup() {
    local package=$1 version=$2 hashes=$3 key=$4
    local dst="$cache/python-wheels/$key"
    if [[ ! -f "$dst/.verified" ]]; then
        local temp
        mkdir -p "$cache/python-wheels"
        temp=$(mktemp -d "$cache/python-wheels/.wheel.XXXXXXXX")
        printf '%s==%s %s\n' "$package" "$version" "$hashes" >"$work/requirements"
        "$python" -m pip --isolated --disable-pip-version-check install --index-url https://pypi.org/simple \
            --only-binary=:all: --require-hashes --no-deps --target "$temp" -r "$work/requirements" ||
            { rm -rf -- "$temp"; die "cannot fetch $package; install it for $python or set the relevant tool override"; }
        touch "$temp/.verified"
        if ! mv -T -- "$temp" "$dst"; then
            rm -rf -- "$temp"
            [[ -f "$dst/.verified" ]] || die "cannot install $package in $dst"
        fi
    fi
    export PYTHONPATH="$dst${PYTHONPATH:+:$PYTHONPATH}"
}
if ! "$python" -c 'from PIL import features; assert features.check("webp")' >/dev/null 2>&1; then
    abi=$("$python" -c 'import sys; print(sys.implementation.cache_tag)')
    wheel_setup pillow 12.3.0 '--hash=sha256:f0606c8bf2cdefea14a43530f7657cbbb7ecf1c4222512492ef4a4434a9501ec --hash=sha256:23d27a3e0307ec2244cc51e7287b919aa68d097504ebe19df4e76a98a3eea5bd --hash=sha256:78cb2c6865a35ab8ff8b75fd122f6033b92a62c82801110e48ddd6c936a45d91 --hash=sha256:0847a763afefb695bc912d7c131e7e0632d4edc1d8698f58ddabec8e46b8b6d3 --hash=sha256:251bf95b67017e27b13d82f5b326234ca62d70f9cf4c2b9032de2358a3b12c7b' "pillow-12.3.0-$abi"
fi
"$python" -c 'from PIL import features; assert features.check("webp")' || die 'Pillow requires WebP support'
if ! command -v "$ffmpeg" >/dev/null; then
    [[ -z "${FFMPEG:-}" ]] || die "FFMPEG not found: $ffmpeg"
    wheel_setup imageio-ffmpeg 0.6.0 '--hash=sha256:c7e46fcec401dd990405049d2e2f475e2b397779df2519b544b8aab515195282' imageio-ffmpeg-0.6.0
    ffmpeg=$("$python" -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())')
fi
ffmpeg=$(realpath -- "$(command -v "$ffmpeg")")
# Keep the selected interpreter's symlink; a venv uses its launcher path
# to locate its own site-packages.
python=$(command -v "$python")
[[ $python == /* ]] || python="$PWD/$python"
if [[ $forge_clut8 == 1 ]]; then
    forge_rev=0c8c95d22c62ef83d63ece24a6dd6d1006f5e0e4
    forge=${PSP_FORGE_CHECKOUT:-$cache/psp-forge-$forge_rev}
    if [[ -z "${PSP_FORGE_CHECKOUT:-}" && ! -e "$forge/.git" && -e "$root/../psp-forge/.git" &&
          "$(git -C "$root/../psp-forge" rev-parse HEAD)" == "$forge_rev" ]]; then
        forge="$root/../psp-forge"
    fi
    if [[ ! -e "$forge/.git" ]]; then
        [[ -z "${PSP_FORGE_CHECKOUT:-}" ]] || die "PSP-Forge checkout not found: $forge"
        need git
        temp=$(mktemp -d "$cache/.forge.XXXXXXXX")
        if ! (
            git -C "$temp" init -q
            git -C "$temp" fetch -q --depth 1 https://github.com/Hauntlight/psp-forge.git "$forge_rev"
            git -C "$temp" checkout -q --detach FETCH_HEAD
            [[ "$(git -C "$temp" rev-parse HEAD)" == "$forge_rev" ]]
        ); then
            rm -rf -- "$temp"; die 'cannot fetch pinned PSP-Forge'
        fi
        if ! mv -T -- "$temp" "$forge"; then
            rm -rf -- "$temp"
            [[ -e "$forge/.git" ]] || die 'cannot install PSP-Forge in cache'
        fi
    fi
    PSP_FORGE_CHECKOUT=$(realpath -e -- "$forge") || die 'PSP-Forge checkout not found'
fi
if [[ $clarity == 1 ]]; then
    # Apply the PSP adapters only to a disposable source copy. Exclude old
    # images, logs and previous builds, even if build/ is a symlink.
    need patch
    stage="$work/clarity"
    psp="$stage/exporters/psp"
    mkdir -p "$psp" "$stage/exporters/psp-rust"
    cp -R "$root"/{core,Makefile,v.mod} "$stage/"
    cp -R "$root/exporters/linux_sdl2" "$stage/exporters/"
    cp -R "$root/exporters/psp-rust/runtime" "$stage/exporters/psp-rust/"
    cp -R "$root/exporters/psp"/{Makefile,boot,runtime,tools,compositor.[ch],*.png,*.at3} "$psp/"
    patch --batch --fuzz=0 -s -d "$psp" -p1 < "$root/exporters/psp/patches/clarity-psp.patch"
    if [[ $edition == Silver || $edition == Sprint ]]; then
        patch --batch --fuzz=0 -s -d "$psp" -p1 < "$root/exporters/psp/patches/silver-psp.patch"
    fi
    if [[ $edition == Sprint ]]; then
        patch --batch --fuzz=0 -s -d "$psp" -p1 < "$root/exporters/psp/patches/sprint-psp.patch"
    fi
    root=$stage
fi
case "$game" in
  *[[:space:]]*) ln -s -- "$game" "$work/game"; game="$work/game" ;;
esac
args=("PSPDEV=$pspdev" "V=$v" "MAXCSO=$maxcso" "FFMPEG=$ffmpeg" "PYTHON=$python" "GAME=$game" "PSP_LOW_MEMORY=$low" "PSP_PERF=$profile" "PSP_BENCHMARK=$factory_bench" "PSP_FACTORY_BENCHMARK=$factory_bench" "FORGE_CLUT8=$forge_clut8")
if [[ $forge_clut8 == 1 ]]; then args+=("PSP_FORGE_CHECKOUT=$PSP_FORGE_CHECKOUT"); fi
if [[ $check == 1 ]]; then
    make -C "$root/exporters/psp" check-umd "${args[@]}"
    exit 0
fi
# Explicit output directory: copy from a safe, configuration-specific staging path.
# The build stays in exporters/psp/build; only the final CSO is copied to --output.
variant=reference
if [[ $math == 1 ]]; then
    variant=rust-math
    mkdir "$work/math"
    cp "$root/exporters/psp-rust/runtime/"{Cargo.toml,render_math.rs,clarity.rs,vram.rs,check-leaf.py} "$work/math/"
    (
        cd "$work/math"
        "$rustup_bin" run "$nightly" cargo rustc -Zbuild-std=core --release --target mipsel-sony-psp -- \
          -C target-feature=+noabicalls -C relocation-model=static --emit "asm=$work/math.s"
        python3 check-leaf.py "$work/math.s" "$work/math-checked.s"
        psp-gcc -c "$work/math-checked.s" -o "$work/render_math-eabi.o"
        psp-readelf -h "$work/render_math-eabi.o" | grep -Eq 'Flags:.*allegrex.*eabi32'
        test -z "$(psp-nm -u "$work/render_math-eabi.o")"
    )
    args+=("PSP_RUST_MATH_OBJ=$work/render_math-eabi.o")
fi
iso_name=OneShot-PSP
if [[ $factory_bench == 1 ]]; then
    variant+=-factory-bench
    iso_name+=-benchmark
elif [[ $profile == 1 ]]; then
    variant+=-profile
    iso_name+=-profile
fi
if [[ $forge_clut8 == 1 ]]; then variant+=-forge-clut8; iso_name+=-forge-clut8; fi
if [[ $low == 1 ]]; then variant+=-32mb; iso_name+=-32mb; fi
build="build/$variant"
make -C "$root/exporters/psp" umd "${args[@]}" "BUILD=$build"
mkdir -p -- "$out"
if [[ $clarity == 1 ]]; then
    name="${iso_name/OneShot-PSP/OneShot-$edition}"
    if [[ $cso == 1 ]]; then
        path="$out/$name.cso"
        install -m 644 "$root/exporters/psp/$build/$iso_name.cso" "$path"
        printf 'CSO: %s\n' "$path"
    else
        path="$out/$name.iso"
        install -m 644 "$root/exporters/psp/$build/umd/OneShot.iso" "$path"
        printf 'ISO: %s\n' "$path"
    fi
    exit 0
fi
path="$out/OneShot-PSP-$variant.cso"
cp -- "$root/exporters/psp/$build/$iso_name.cso" "$work/ready.cso"
install -m 644 "$work/ready.cso" "$path"
printf 'CSO: %s\n' "$path"
