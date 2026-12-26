#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/build-kernel.yml"

grep -Fq 'options: ["6.6.89", "6.6.127", "Both"]' "$WORKFLOW"
grep -Fq "kernel_source: \${{ fromJSON(inputs.config_only && '[\"6.6.89\",\"6.6.127\"]'" "$WORKFLOW"
grep -Fq "ksu: \${{ fromJSON(inputs.ksu == 'all' && '[\"next\",\"finasu\",\"sukisu\",\"kazesu\",\"bakasu\"]'" "$WORKFLOW"
grep -Fq 'fail-fast: false' "$WORKFLOW"
grep -Fq 'name: MAJESTY-CONFIG-INPUT-${{ matrix.kernel_source }}-${{ matrix.ksu }}' "$WORKFLOW"
grep -Fq 'pattern: MAJESTY-CONFIG-INPUT-*' "$WORKFLOW"
grep -Fq 'name: MAJESTY-CONFIG-AUDIT' "$WORKFLOW"
grep -Fq 'python3 scripts/compare_kernel_configs.py' "$WORKFLOW"
grep -Fq 'https://github.com/jonhkimreyes-prog/samsung_a146u_kernel_source.git' "$WORKFLOW"
grep -Fq 'Restore Bazel action cache' "$WORKFLOW"
grep -Fq 'restore-keys: ${{ steps.cache-key.outputs.bazel_cas_restore_prefix }}' "$WORKFLOW"
grep -Fq 'Fetch previous successful build timing baseline' "$WORKFLOW"
grep -Fq 'name: SM-A146P-${{ matrix.kernel_source }}-${{ matrix.ksu }}-TIMING-${{ github.run_number }}' "$WORKFLOW"
grep -Fq 'source "$GITHUB_WORKSPACE/scripts/fetch_kleaf_project.sh"' "$WORKFLOW"
grep -Fq 'https://android.googlesource.com/platform/prebuilts/bazel/linux-x86_64' "$WORKFLOW"
grep -Fq 'BAZEL_REVISION=5c92123af5646d469fc53ef61994f5bca0306f66' "$WORKFLOW"
grep -Fq 'BAZEL_NAME=bazel_nojdk-1e02f45c81bdf4ff68eb69e6ae834e56aeabcf5b-linux-x86_64' "$WORKFLOW"
grep -Fq '+/$BAZEL_REVISION/$BAZEL_NAME?format=TEXT' "$WORKFLOW"
! grep -Fq '+archive/5c92123af5646d469fc53ef61994f5bca0306f66.tar.gz' "$WORKFLOW"
grep -Fq 'CLANG_METADATA_REVISION=921f6da692b1ffc96a0daa7e741373f0089d40b0' "$WORKFLOW"
grep -Fq '+archive/${CLANG_METADATA_REVISION}/kleaf.tar.gz' "$WORKFLOW"
grep -Fq '+archive/${CLANG_METADATA_REVISION}/clang-${CLANG_VERSION}.tar.gz' "$WORKFLOW"
grep -Fq 'chmod 0755 "$BAZEL_BINARY"' "$WORKFLOW"
grep -Fq 'ln -sfn ../../../../prebuilts/bazel/linux-x86_64/bazel "$BAZEL_LINK"' "$WORKFLOW"
grep -Fq '"$BAZEL_LINK" --version' "$WORKFLOW"
STALE_SOURCE_OWNER="Miku749"
! git -C "$ROOT" grep -Fq "${STALE_SOURCE_OWNER}/samsung_a146u_kernel_source"
grep -Fq 'set_symbol ZRAM y' "$ROOT/scripts/generate_optional_features_config.sh"
grep -Fq 'set_symbol ZSMALLOC y' "$ROOT/scripts/generate_optional_features_config.sh"
grep -Fq 'set_symbol ZRAM_WRITEBACK y' "$ROOT/scripts/generate_optional_features_config.sh"
! grep -Fq 'zram_writeback:' "$WORKFLOW"
! grep -Fq 'FEATURE_ZRAM_WRITEBACK' "$WORKFLOW"
grep -Fq 'name: SM-A146P-${{ matrix.kernel_source }}-${{ env.ROOT_LABEL }}-BUILD-MANIFEST' "$WORKFLOW"
grep -Fq "if: \${{ matrix.kernel_source == '6.6.127' }}" "$WORKFLOW"
grep -Fq "if: \${{ matrix.kernel_source == '6.6.89' }}" "$WORKFLOW"
grep -Fq 'KERNEL_SOURCE: ${{ matrix.kernel_source }}' "$WORKFLOW"
grep -Fq 'if: ${{ inputs.config_only }}' "$WORKFLOW"
grep -Fq 'pattern: SM-A146P-*.zip' "$WORKFLOW"
grep -Fq 'merge-multiple: true' "$WORKFLOW"
[[ "$(grep -Fc 'inputs.kernel_source' "$WORKFLOW")" -eq 1 ]]

managers=(next finasu sukisu kazesu bakasu)
for selection in 6.6.89 6.6.127 Both; do
    case "$selection" in
        6.6.89|6.6.127) sources=("$selection") ;;
        Both) sources=(6.6.89 6.6.127) ;;
    esac

    combinations=()
    manifest_names=()
    for source in "${sources[@]}"; do
        for manager in "${managers[@]}"; do
            combinations+=("$source|$manager")
            case "$manager" in
                next) label=KSUN ;;
                finasu) label=FINASU ;;
                sukisu) label=SUKISU ;;
                kazesu) label=KAZESU ;;
                bakasu) label=BAKASU ;;
            esac
            manifest_names+=("SM-A146P-$source-$label-BUILD-MANIFEST")
        done
    done

    if [[ "$selection" == Both ]]; then
        [[ "${#combinations[@]}" -eq 10 ]]
        [[ "${combinations[0]}" == '6.6.89|next' ]]
        [[ "${combinations[4]}" == '6.6.89|bakasu' ]]
        [[ "${combinations[5]}" == '6.6.127|next' ]]
        [[ "${combinations[9]}" == '6.6.127|bakasu' ]]
        [[ "$(printf '%s\n' "${manifest_names[@]}" | sort -u | wc -l)" -eq 10 ]]
    else
        [[ "${#combinations[@]}" -eq 5 ]]
    fi
done

echo "Both source matrix expands to ten manager builds"
