#!/usr/bin/env bash
set -euo pipefail

ROOT_LABEL="${1:?Usage: $0 <root-label> <root-version> <kernel-release>}"
ROOT_VERSION="${2:?Usage: $0 <root-label> <root-version> <kernel-release>}"
KERNEL_RELEASE="${3:?Usage: $0 <root-label> <root-version> <kernel-release>}"

case "$KERNEL_RELEASE" in
    6.6.89-A146PXXSMEZK1-dirty-MAJESTY)
        KERNEL_VERSION="6.6.89"
        ;;
    6.6.127-A146PXXSMEZK1-dirty-MAJESTY)
        KERNEL_VERSION="6.6.127"
        ;;
    *)
        printf 'Unexpected kernel release: %s\n' "$KERNEL_RELEASE" >&2
        exit 1
        ;;
esac

case "$ROOT_LABEL" in
    SUKISU|KSUN|FINASU|BAKASU)
        FILENAME="SM-A146P-${ROOT_LABEL}${ROOT_VERSION}-BUILT-IN-SUSFS-${KERNEL_VERSION}-MAJESTY.zip"
        ;;
    KAZESU)
        FILENAME="SM-A146P-KAZESU${ROOT_VERSION}-BUILT-IN-${KERNEL_VERSION}-MAJESTY.zip"
        ;;
    NONE)
        FILENAME="SM-A146P-NONE-BUILT-IN-${KERNEL_VERSION}-MAJESTY.zip"
        ;;
    *)
        printf 'Unsupported root label: %s\n' "$ROOT_LABEL" >&2
        exit 1
        ;;
esac

printf '%s\n' "$FILENAME"
