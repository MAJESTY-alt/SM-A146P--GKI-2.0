#!/usr/bin/env bash

kernel_source_localversion() {
    case "$1" in
        6.6.89|6.6.127)
            printf '%s\n' '-A146PXXSMEZK1-dirty-MAJESTY'
            ;;
        *)
            printf 'Unsupported kernel source: %s\n' "$1" >&2
            return 1
            ;;
    esac
}

kernel_source_localversion() {
    case "$1" in
        6.6.89)
            printf '%s\n' '-android15-8-A146PXXULEZJ3-MAJESTY'
            ;;
        6.6.127)
            printf '%s\n' '-A146PXXULEZJ3-MAJESTY'
            ;;
        *)
            printf 'Unsupported kernel source: %s\n' "$1" >&2
            return 1
            ;;
    esac
}

kernel_source_validate_makefile() {
    local source="$1"
    local makefile="$2"
    local expected_version actual_version

    expected_version="$(kernel_source_expected_version "$source")" || return 1
    [[ -f "$makefile" ]] || {
        printf 'Kernel Makefile not found: %s\n' "$makefile" >&2
        return 1
    }

    actual_version="$(awk '
        /^VERSION = / { major = $3 }
        /^PATCHLEVEL = / { minor = $3 }
        /^SUBLEVEL = / { patch = $3 }
        END {
            if (major == "" || minor == "" || patch == "") exit 1
            print major "." minor "." patch
        }
    ' "$makefile")" || {
        printf 'Could not read Linux version metadata from %s\n' "$makefile" >&2
        return 1
    }

    [[ "$actual_version" == "$expected_version" ]] || {
        printf 'Selected source %s expects Linux %s, found %s\n' \
            "$source" "$expected_version" "$actual_version" >&2
        return 1
    }

    printf '%s\n' "$actual_version"
}
