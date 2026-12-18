#!/usr/bin/env bash
set -euo pipefail

ROOT="${1:-.}"
FLAVOR="${2:-next}"
ROOT="$(cd "$ROOT" && pwd)"

case "$FLAVOR" in
    next)
        SOURCE="$ROOT/kernel-6.6/KernelSU-Next"
        LABEL="KSUN"
        ;;
    sukisu)
        SOURCE="$ROOT/kernel-6.6/SukiSU-Nova"
        LABEL="SUKISU"
        ;;
    finasu)
        SOURCE="$ROOT/FinaSU"
        LABEL="FINASU"
        ;;
    kazesu)
        SOURCE="$ROOT/kernel-6.6/KernelSU"
        LABEL="KAZESU"
        ;;
    none)
        echo "ROOT_LABEL=NONE"
        echo "ROOT_VERSION=none"
        echo "ROOT_VERSION_NAME=none"
        echo "ROOT_COMMIT=none"
        exit 0
        ;;
    *)
        echo "ERROR: Unknown root flavor: $FLAVOR" >&2
        exit 1
        ;;
esac

[[ -d "$SOURCE/.git" ]] || {
    echo "ERROR: Source not found: $SOURCE" >&2
    exit 1
}

COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"
VERSION_NAME=""

case "$FLAVOR" in

    finasu)
        VERSION_NAME="$(git -C "$SOURCE" describe --tags --always)"
        VERSION="${VERSION_NAME#v}"
        ;;

    sukisu)
        BUILD_VERSION_FILE="$ROOT/out/dist/sukisu-version-code.txt"
        BUILD_COMMIT_FILE="$ROOT/out/dist/sukisu-source-commit.txt"

        SAVED_COMMIT=""

        if [[ -s "$BUILD_COMMIT_FILE" ]]; then
            SAVED_COMMIT="$(cat "$BUILD_COMMIT_FILE")"
        fi

        if [[ -s "$BUILD_VERSION_FILE" &&
              "$SAVED_COMMIT" == "$COMMIT" ]]; then

            VERSION="$(cat "$BUILD_VERSION_FILE")"

            [[ "$VERSION" =~ ^[0-9]+$ ]] || {
                echo "ERROR: Invalid saved SukiSU version." >&2
                exit 1
            }

        else
            MAKEFILE="$SOURCE/kernel/Makefile"

            [[ -f "$MAKEFILE" ]] || {
                echo "ERROR: SukiSU kernel Makefile missing." >&2
                exit 1
            }

            VERSION_BASE="$(
                sed -nE \
                    's/^VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                    "$MAKEFILE" | head -n1
            )"

            VERSION_OFFSET="$(
                sed -nE \
                    's/^VERSION_OFFSET[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                    "$MAKEFILE" | head -n1
            )"

            [[ "$VERSION_BASE" =~ ^[0-9]+$ ]] || {
                echo "ERROR: Invalid SukiSU VERSION_BASE." >&2
                exit 1
            }

            [[ "$VERSION_OFFSET" =~ ^[0-9]+$ ]] || {
                echo "ERROR: Invalid SukiSU VERSION_OFFSET." >&2
                exit 1
            }

           # Resolve Manager version from upstream main
            git -C "$SOURCE" fetch --quiet --force origin \
                "+refs/heads/main:refs/remotes/origin/main"

            MANAGER_BUILD_FILE="$ROOT/out/dist/sukisu-manager-build.gradle.kts"
            MANAGER_APP_BUILD_FILE="$ROOT/out/dist/sukisu-manager-app-build.gradle.kts"
            mkdir -p "$(dirname "$MANAGER_BUILD_FILE")"

            git -C "$SOURCE" show \
                refs/remotes/origin/main:manager/build.gradle.kts \
                > "$MANAGER_BUILD_FILE"

            git -C "$SOURCE" show \
                refs/remotes/origin/main:manager/app/build.gradle.kts \
                > "$MANAGER_APP_BUILD_FILE"

            MANAGER_MAJOR="$(
                sed -nE 's/^[[:space:]]*val major = ([0-9]+).*$/\1/p' \
                    "$MANAGER_BUILD_FILE" | head -n1
            )"

            MANAGER_END="$(
                sed -nE 's/^[[:space:]]*val end = ([0-9]+).*$/\1/p' \
                    "$MANAGER_BUILD_FILE" | head -n1
            )"

            [[ "$MANAGER_MAJOR" =~ ^[0-9]+$ ]] || {
                echo "ERROR: Cannot read Manager major version." >&2
                exit 1
            }

            [[ "$MANAGER_END" =~ ^-?[0-9]+$ ]] || {
                echo "ERROR: Cannot read Manager version offset." >&2
                exit 1
            }

            grep -Fq 'return major * 10000 + commitCount + end' \
                "$MANAGER_BUILD_FILE" || {
                    echo "ERROR: Unknown Manager version formula." >&2
                    exit 1
                }

            grep -Fq 'versionCode = managerVersionCode' \
                "$MANAGER_APP_BUILD_FILE" || {
                    echo "ERROR: Manager app version assignment changed." >&2
                    exit 1
                }

            [[ "$VERSION_BASE" -eq "$((MANAGER_MAJOR * 10000))" ]] || {
                echo "ERROR: Kernel and Manager version bases disagree." >&2
                exit 1
            }

            COUNT="$(
                git -C "$SOURCE" rev-list --count refs/remotes/origin/main
            )"

            [[ "$COUNT" =~ ^[0-9]+$ ]] || {
                echo "ERROR: Cannot resolve Manager commit count." >&2
                exit 1
            }

            VERSION=$((MANAGER_MAJOR * 10000 + COUNT + MANAGER_END))
            ;;
    kazesu)
        KBUILD_FILE="$SOURCE/kernel/Kbuild"
        MANAGER_BUILD_FILE="$SOURCE/manager/build.gradle.kts"

        [[ -f "$KBUILD_FILE" ]] || {
            echo "ERROR: KazeSU kernel/Kbuild missing." >&2
            exit 1
        }

        [[ -f "$MANAGER_BUILD_FILE" ]] || {
            echo "ERROR: KazeSU manager/build.gradle.kts missing." >&2
            exit 1
        }

        VERSION_BASE="$(
            sed -nE \
                's/^[[:space:]]*VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                "$KBUILD_FILE" | head -n1
        )"

        VERSION_OFFSET="$(
            sed -nE \
                's/^[[:space:]]*VERSION_OFFSET[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                "$KBUILD_FILE" | head -n1
        )"

        MANAGER_MAJOR="$(
            sed -nE \
                's/^[[:space:]]*val major = ([0-9]+).*$/\1/p' \
                "$MANAGER_BUILD_FILE" | head -n1
        )"

        MANAGER_END="$(
            sed -nE \
                's/^[[:space:]]*val end = ([0-9]+).*$/\1/p' \
                "$MANAGER_BUILD_FILE" | head -n1
        )"

        [[ "$VERSION_BASE" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot read KazeSU kernel VERSION_BASE." >&2
            exit 1
        }

        [[ "$VERSION_OFFSET" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot read KazeSU kernel VERSION_OFFSET." >&2
            exit 1
        }

        [[ "$MANAGER_MAJOR" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot read KazeSU Manager major version." >&2
            exit 1
        }

        [[ "$MANAGER_END" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot read KazeSU Manager version offset." >&2
            exit 1
        }

        # Ensure the selected upstream files still use the formulas
        # this resolver understands.
        grep -Fq \
            'return major * 10000 + commitCount + end' \
            "$MANAGER_BUILD_FILE" || {
                echo "ERROR: Unknown KazeSU Manager version formula." >&2
                exit 1
            }

        grep -Fq \
            'rev-list", "--count", "HEAD"' \
            "$MANAGER_BUILD_FILE" || {
                echo "ERROR: Unknown KazeSU Manager commit-count method." >&2
                exit 1
            }

        [[ "$VERSION_BASE" -eq "$((MANAGER_MAJOR * 10000))" ]] || {
            echo "ERROR: Kernel and Manager version bases disagree." >&2
            exit 1
        }

        [[ "$VERSION_OFFSET" -eq "$MANAGER_END" ]] || {
            echo "ERROR: Kernel and Manager version offsets disagree." >&2
            echo "Kernel offset: $VERSION_OFFSET" >&2
            echo "Manager offset: $MANAGER_END" >&2
            exit 1
        }

        COUNT="$(git -C "$SOURCE" rev-list --count HEAD)"

        [[ "$COUNT" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot count KazeSU commits at HEAD." >&2
            exit 1
        }

        KERNEL_VERSION=$((VERSION_BASE + COUNT + VERSION_OFFSET))

        MANAGER_VERSION=$((MANAGER_MAJOR * 10000 + COUNT + MANAGER_END))

        [[ "$KERNEL_VERSION" -eq "$MANAGER_VERSION" ]] || {
            echo "ERROR: KazeSU kernel/Manager version calculation mismatch." >&2
            echo "Kernel: $KERNEL_VERSION" >&2
            echo "Manager: $MANAGER_VERSION" >&2
            exit 1
        }

        VERSION="$KERNEL_VERSION"

        VERSION_NAME="$(
            git -C "$SOURCE" describe \
                --tags --always --abbrev=0 \
                --match 'v[0-9]*' 2>/dev/null || true
        )"

        [[ -n "$VERSION_NAME" ]] || {
            VERSION_NAME="$(git -C "$SOURCE" describe --tags --always)"
        }

        echo "KazeSU source commit: $COMMIT" >&2
        echo "KazeSU commit count: $COUNT" >&2
        echo "KazeSU kernel version: $KERNEL_VERSION" >&2
        echo "KazeSU Manager version: $MANAGER_VERSION" >&2
        echo "KazeSU source version: $VERSION_NAME" >&2
        ;;

    next)
        BRANCH="$(git -C "$SOURCE" branch --show-current)"
        BASE_BRANCH="${BRANCH%%-*}"

        BASE_COMMIT="$(
            git -C "$SOURCE" merge-base \
                HEAD "refs/remotes/origin/$BASE_BRANCH" 2>/dev/null ||
            git -C "$SOURCE" merge-base \
                HEAD refs/remotes/origin/main 2>/dev/null ||
            git -C "$SOURCE" rev-parse HEAD
        )"

        COUNT="$(git -C "$SOURCE" rev-list --count "$BASE_COMMIT")"
        VERSION=$((30000 + COUNT))
        VERSION_NAME="$(git -C "$SOURCE" describe --tags --always)"
        ;;

esac

[[ "$VERSION" =~ ^[0-9]+$ ]] || {
    echo "ERROR: Invalid resolved version: $VERSION" >&2
    exit 1
}

echo "ROOT_LABEL=$LABEL"
echo "ROOT_VERSION=$VERSION"
echo "ROOT_VERSION_NAME=$VERSION_NAME"
echo "ROOT_COMMIT=$COMMIT"
