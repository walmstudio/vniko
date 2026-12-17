#!/usr/bin/env bash
# Sourced by the host exporters; the caller sets cache and work.
bootstrap_v() {
    if [[ -n ${V:-} ]]; then
        v=$(command -v -- "$V") || { echo "vniko: V executable not found: $V" >&2; return 1; }
    else
        local version=0.5.2 package=v_linux.zip
        local sha=86caf9e70c3342d48ef19eb4f6c47b709f18c90ae86255520d5c29df6b482e23
        v="$cache/v-$version/v/v"
        if [[ ! -x "$v" ]]; then
            [[ "$(uname -s):$(uname -m)" == Linux:x86_64 ]] || {
                echo 'vniko: automatic V setup supports Linux x86_64; set V=/path/to/v.' >&2; return 1;
            }
            curl --fail --silent --show-error --location --retry 2 \
                "https://github.com/vlang/v/releases/download/$version/$package" -o "$work/$package" || return
            printf '%s  %s\n' "$sha" "$work/$package" | sha256sum --check --status || {
                echo 'vniko: V archive SHA-256 mismatch.' >&2; return 1;
            }
            local temp
            temp=$(mktemp -d "$cache/.v-$version.XXXXXXXX") || return
            if ! unzip -q "$work/$package" -d "$temp" || [[ ! -x "$temp/v/v" ]]; then
                rm -rf -- "$temp"; echo 'vniko: could not unpack V.' >&2; return 1
            fi
            # The rename is atomic within this cache filesystem.
            if ! mv -T -- "$temp" "$cache/v-$version"; then
                rm -rf -- "$temp"
                [[ -x "$v" ]] || return 1
            fi
        fi
    fi
    v=$(realpath -- "$v") || return
    export V_C_ERROR_BUG_REPORT_DISABLED=1
    export VMODULES="${VMODULES:-$cache/vmodules}" VCACHE="${VCACHE:-$cache/vcache}"
    mkdir -p -- "$VMODULES" "$VCACHE"
}
