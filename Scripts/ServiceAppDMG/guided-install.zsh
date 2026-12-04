#!/bin/zsh

set -euo pipefail

PACKAGE_ROOT="${0:A:h}"
GUIDE_TOOL="$PACKAGE_ROOT/Tools/torrentcore_guided_install.py"

for argument in "$@"; do
    case "$argument" in
        --package-root|--package-root=*)
            print -ru2 -- "The mounted DMG package path is supplied automatically."
            exit 2
            ;;
    esac
done

[[ -f "$GUIDE_TOOL" ]] || {
    print -ru2 -- "Embedded guided installer is missing: $GUIDE_TOOL"
    exit 1
}

exec python3 "$GUIDE_TOOL" --package-root "$PACKAGE_ROOT" "$@"
