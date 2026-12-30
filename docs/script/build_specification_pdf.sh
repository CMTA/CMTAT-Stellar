#!/bin/bash
# Build the PDF versions of the documentation: each one is a cover page followed
# by a Markdown file, with links that work outside the repository.
#
# What it needs and how to use it: README.md, in the same folder.

set -euo pipefail

# ---- Settings of this project ------------------------------------------------
# Paths are relative to the root of the repository.

# Folder of the cover pages and of the PDFs.
OUTPUT_DIR="docs/specification"

# One line per PDF:
# name of the PDF (the version is added) | Markdown file | cover page | page orientation.
# Use landscape for a document with wide tables. The cover page is always portrait.
DOCUMENTS=(
    "CMTATStellarOverview|README.md|coverpage_overview_CMTA|portrait"
    "CMTATStellarSpecification|docs/README.md|coverpage_CMTA|portrait"
    "CMTATStellarAssessment|docs/equivalency-assessment.md|coverpage_assessment_CMTA|landscape"
)

# ---- End of the settings -----------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RENDER_DIR="$SCRIPT_DIR/pdf"
BUILD_DIR="$RENDER_DIR/build"

usage() {
    echo "Usage: $0 [--covers] <version>"
    echo ""
    echo "  <version>   release tag, for example v0.1.0. The links of the PDFs point to it."
    echo "  --covers    first export the cover pages (.odg) to PDF again, with LibreOffice."
    echo "              Use it after changing a cover page."
}

fail() {
    echo "Error: $1" >&2
    exit 1
}

need() {
    command -v "$1" >/dev/null 2>&1 || fail "'$1' is not installed. $2"
}

COVERS=0
VERSION=""
while [ $# -gt 0 ]; do
    case "$1" in
        --covers) COVERS=1 ;;
        -h | --help)
            usage
            exit 0
            ;;
        -*) fail "unknown option '$1' (see --help)" ;;
        *)
            [ -z "$VERSION" ] || fail "only one version is accepted (see --help)"
            VERSION="$1"
            ;;
    esac
    shift
done
if [ -z "$VERSION" ]; then
    usage >&2
    exit 1
fi
[[ "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] \
    || fail "'$VERSION' is not a version such as v0.1.0 or v0.1.0-rc1."

need git "Install it from https://git-scm.com"
need node "Install Node.js 22 or later from https://nodejs.org"
need npm "It comes with Node.js, from https://nodejs.org"
need qpdf "Install it with 'apt install qpdf' or 'brew install qpdf'."
[ "$(node -p 'Number(process.versions.node.split(".")[0]) >= 22')" = "true" ] \
    || fail "Node.js 22 or later is needed, found $(node --version)."

ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
cd "$ROOT"
mkdir -p "$BUILD_DIR"

# The packages are pinned by package-lock.json.
if ! (cd "$RENDER_DIR" && npm ls >/dev/null 2>&1); then
    echo "Installing the packages of docs/script/pdf"
    (cd "$RENDER_DIR" && npm ci --ignore-scripts --no-audit --no-fund)
fi

if [ "$COVERS" -eq 1 ]; then
    OFFICE="$(command -v soffice || command -v libreoffice || true)"
    if [ -z "$OFFICE" ] && [ -x "/Applications/LibreOffice.app/Contents/MacOS/soffice" ]; then
        OFFICE="/Applications/LibreOffice.app/Contents/MacOS/soffice"
    fi
    [ -n "$OFFICE" ] || fail "LibreOffice is not installed. It is only needed for --covers."
    # A new folder each time: LibreOffice can fail and still exit 0, and an older
    # export must not pass for the new one.
    export_dir="$(mktemp -d "$BUILD_DIR/covers-XXXXXX")"
    for document in "${DOCUMENTS[@]}"; do
        IFS='|' read -r _ _ cover _ <<<"$document"
        [ -f "$OUTPUT_DIR/$cover.odg" ] || fail "cover page not found: $OUTPUT_DIR/$cover.odg"
        "$OFFICE" --headless "-env:UserInstallation=file://$BUILD_DIR/libreoffice" \
            --convert-to pdf --outdir "$export_dir" "$OUTPUT_DIR/$cover.odg" >/dev/null 2>&1 || true
        [ -s "$export_dir/$cover.pdf" ] || fail "LibreOffice did not export $cover.odg"
        cp "$export_dir/$cover.pdf" "$OUTPUT_DIR/$cover.pdf"
        echo "Exported $OUTPUT_DIR/$cover.pdf"
    done
fi

# Build everything first, so that a failure leaves the existing PDFs as they are.
for document in "${DOCUMENTS[@]}"; do
    IFS='|' read -r name source cover orientation <<<"$document"
    cover_pdf="$OUTPUT_DIR/$cover.pdf"
    [ -f "$source" ] || fail "Markdown file not found: $source"
    [ -f "$cover_pdf" ] || fail "cover page not found: $cover_pdf (create it with --covers)"

    if ! command -v pdftotext >/dev/null 2>&1; then
        echo "Note: pdftotext is not installed, so the version shown on $cover.pdf was not checked."
    else
        cover_text="$(pdftotext "$cover_pdf" -)"
        grep -qE "(^|[^0-9A-Za-z.])${VERSION//./\\.}([^0-9A-Za-z.-]|\$)" <<<"$cover_text" \
            || fail "$cover_pdf does not show $VERSION. Update $cover.odg, then run again with --covers."
    fi

    echo ""
    echo "== $name, from $source"
    # Images stay relative, so the converted copy must be beside its source.
    converted="$(dirname "$source")/README_UPDATE.md"
    "$SCRIPT_DIR/convert_links_for_pdf.sh" "$VERSION" "$ROOT/$source" "$ROOT/$converted"
    node "$RENDER_DIR/render.mjs" "$converted" "$BUILD_DIR/$name-body.pdf" "$orientation"
    # The Markdown part is the main input: this keeps its bookmarks and links.
    qpdf "$BUILD_DIR/$name-body.pdf" --pages "$cover_pdf" 1 "$BUILD_DIR/$name-body.pdf" 1-z -- \
        "$BUILD_DIR/$name.pdf"
    qpdf --check "$BUILD_DIR/$name.pdf" >/dev/null
done

echo ""
for document in "${DOCUMENTS[@]}"; do
    IFS='|' read -r name _ <<<"$document"
    output="$OUTPUT_DIR/${name}V${VERSION#v}.pdf"
    cp "$BUILD_DIR/$name.pdf" "$output"
    echo "Created $output ($(qpdf --show-npages "$output") pages)"
done
echo "Look through the pages before publishing them."
