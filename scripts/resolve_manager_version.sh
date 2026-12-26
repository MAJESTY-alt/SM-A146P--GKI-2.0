#!/usr/bin/env bash
set -euo pipefail

ROOT="${1:-.}"
FLAVOR="${2:-next}"
ROOT="$(cd "$ROOT" && pwd)"
KERNEL_DIR="${KERNEL_DIR:-$ROOT/kernel-6.6}"

case "$FLAVOR" in
    next)
        SOURCE="$KERNEL_DIR/KernelSU-Next"
        LABEL="KSUN"
        ;;
    sukisu)
        SOURCE="$KERNEL_DIR/SukiSU-Nova"
        LABEL="SUKISU"
        ;;
    finasu)
        SOURCE="${KERNEL_DIR:-$ROOT/kernel-6.6}/FinaSU"
        [[ -d "$SOURCE" ]] || SOURCE="$ROOT/FinaSU"
        LABEL="FINASU"
        ;;
    kazesu)
        SOURCE="$KERNEL_DIR/KernelSU"
        LABEL="KAZESU"
        ;;    
    bakasu)
        SOURCE="$KERNEL_DIR/BakaSU"
        LABEL="BAKASU"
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

git -C "$SOURCE" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    echo "ERROR: Source not found: $SOURCE" >&2
    exit 1
}

COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"
VERSION_NAME=""
ROOT_GIT_VERSION=""
ROOT_GIT_TAG=""
ROOT_VERSION_FULL=""

case "$FLAVOR" in

    finasu)
        COUNT="$(git -C "$SOURCE" rev-list --count HEAD)"

        [[ "$COUNT" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot count FinaSU commits." >&2
            exit 1
        }

        VERSION=$((30000 + COUNT))
        VERSION_NAME="$(git -C "$SOURCE" describe --tags --always)"
        ROOT_GIT_VERSION="$COUNT"
        VERSION_TAG="$(
            git -C "$SOURCE" describe --tags --abbrev=0 HEAD 2>/dev/null |
                sed 's/^v//' || true
        )"
        VERSION_SHA="$(git -C "$SOURCE" rev-parse --short=8 HEAD)"
        VERSION_BRANCH="$(git -C "$SOURCE" rev-parse --abbrev-ref HEAD)"
        ROOT_VERSION_FULL="v${VERSION_TAG:-unknown}-${VERSION_SHA}@${VERSION_BRANCH}"

        echo "FinaSU commit count: $COUNT" >&2
        echo "FinaSU Manager/kernel version: $VERSION" >&2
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
            VERSION_FILE="$SOURCE/kernel/kbuild-config/version.mk"

            [[ -f ""$VERSION_FILE"" ]] || {
                echo "ERROR: SukiSU version configuration missing: $VERSION_FILE" >&2
            }

            VERSION_BASE="$(
                sed -nE \
                    's/^[[:space:]]*VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                    ""$VERSION_FILE"" | head -n1
            )"

            VERSION_OFFSET="$(
                sed -nE \
                    's/^[[:space:]]*VERSION_OFFSET[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                    ""$VERSION_FILE"" | head -n1
            )"

            VERSION_BRANCH="$(
                sed -nE \
                    's/^[[:space:]]*REPO_BRANCH[[:space:]]*:?=[[:space:]]*([A-Za-z0-9._/-]+).*$/\1/p' \
                    ""$VERSION_FILE"" | head -n1
            )"

            [[ "$VERSION_BASE" =~ ^[0-9]+$ ]] || {
                echo "ERROR: Cannot read SukiSU VERSION_BASE." >&2
                exit 1
            }

            [[ "$VERSION_OFFSET" =~ ^-?[0-9]+$ ]] || {
                echo "ERROR: Cannot read SukiSU VERSION_OFFSET." >&2
                exit 1
            }

            [[ -n "$VERSION_BRANCH" ]] || {
                echo "ERROR: Cannot read SukiSU REPO_BRANCH." >&2
                exit 1
            }

            grep -Eq \
                'KSU_VERSION[[:space:]]*:?[[:space:]]*=.*VERSION_BASE.*LOCAL_COUNT.*VERSION_OFFSET' \
                ""$VERSION_FILE"" || {
                    echo "ERROR: Unknown SukiSU upstream version formula." >&2
                    exit 1
                }

            # Fetch complete upstream Manager version history.
            if [[ "$(git -C "$SOURCE" rev-parse --is-shallow-repository)" == "true" ]]; then
                git -C "$SOURCE" fetch --quiet --unshallow origin \
                    "+refs/heads/$VERSION_BRANCH:refs/remotes/origin/$VERSION_BRANCH"
            else
                git -C "$SOURCE" fetch --quiet --force origin \
                    "+refs/heads/$VERSION_BRANCH:refs/remotes/origin/$VERSION_BRANCH"
            fi

            COUNT="$(
                git -C "$SOURCE" rev-list --count \
                    "refs/remotes/origin/$VERSION_BRANCH"
            )"

            [[ "$COUNT" =~ ^[0-9]+$ ]] || {
                echo "ERROR: Cannot count SukiSU upstream commits." >&2
                exit 1
            }

            VERSION=$((VERSION_BASE + COUNT + VERSION_OFFSET))

            VERSION_NAME="$(
                git -C "$SOURCE" describe --tags --always \
                    "refs/remotes/origin/$VERSION_BRANCH"
            )"

            echo "SukiSU version branch: $VERSION_BRANCH" >&2
            echo "SukiSU commit count: $COUNT" >&2
            echo "SukiSU Manager/kernel version code: $VERSION" >&2
        fi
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
        MANAGER_BUILD_FILE="$SOURCE/manager/build.gradle.kts"
        [[ -f "$MANAGER_BUILD_FILE" ]] || {
            echo "ERROR: KernelSU-Next manager/build.gradle.kts is missing." >&2
            exit 1
        }
        MANAGER_MAJOR="$(
            sed -nE 's/^[[:space:]]*val major = ([0-9]+).*$/\1/p' \
                "$MANAGER_BUILD_FILE" | head -n1
        )"
        [[ "$MANAGER_MAJOR" == 1 ]] || {
            echo "ERROR: KernelSU-Next Manager major version does not match the Kbuild formula." >&2
            exit 1
        }
        grep -Fq 'return major * 30000 + commitCount' "$MANAGER_BUILD_FILE" || {
            echo "ERROR: Unknown KernelSU-Next Manager version formula." >&2
            exit 1
        }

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
        ROOT_GIT_VERSION="$COUNT"
        ROOT_GIT_TAG="$(
            git -C "$SOURCE" describe --tags --abbrev=0 "$BASE_COMMIT" 2>/dev/null
        )"
        [[ -n "$ROOT_GIT_TAG" ]] || {
            echo "ERROR: Cannot resolve KernelSU-Next version tag for $BASE_COMMIT." >&2
            exit 1
        }
        ROOT_VERSION_FULL="$ROOT_GIT_TAG"
        APP_DESCRIBE="$(
            git -C "$SOURCE" describe --tags --long --abbrev=8 "$BASE_COMMIT"
        )"
        if [[ "$APP_DESCRIBE" =~ ^(.+)-([0-9]+)-g([0-9a-f]{8})$ ]]; then
            [[ "${BASH_REMATCH[1]}" == "$ROOT_GIT_TAG" ]] || {
                echo "ERROR: KernelSU-Next Manager tag formula changed unexpectedly." >&2
                exit 1
            }
            VERSION_NAME="${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-g${BASH_REMATCH[3]}"
        else
            echo "ERROR: Cannot resolve KernelSU-Next Manager version name: $APP_DESCRIBE" >&2
            exit 1
        fi
        ;;
    
   bakasu)
        COUNT="$(git -C "$SOURCE" rev-list --count HEAD)"

        [[ "$COUNT" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot count BakaSU commits." >&2
            exit 1
        }

        VERSION=$((30000 + COUNT + 700))
        VERSION_NAME="$(git -C "$SOURCE" describe --tags --always)"

        echo "BakaSU commit count: $COUNT" >&2
        echo "BakaSU Manager/kernel version: $VERSION" >&2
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
if [[ "$FLAVOR" == "finasu" ]]; then
    echo "ROOT_GIT_VERSION=$ROOT_GIT_VERSION"
    echo "ROOT_GIT_TAG=$VERSION_TAG"
    echo "ROOT_VERSION_FULL=$ROOT_VERSION_FULL"
elif [[ "$FLAVOR" == "next" ]]; then
    echo "ROOT_GIT_VERSION=$ROOT_GIT_VERSION"
    echo "ROOT_GIT_TAG=$ROOT_GIT_TAG"
    echo "ROOT_VERSION_FULL=$ROOT_VERSION_FULL"
fi
