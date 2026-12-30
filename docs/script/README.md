# PDF versions of the documentation

`build_specification_pdf.sh` creates the two PDFs of [docs/specification](../specification). Each one is a cover page followed by a Markdown file:

| PDF | Content | Cover page |
| --- | --- | --- |
| `CMTATStellarOverviewV<version>.pdf` | [README.md](../../README.md) at the root | `coverpage_overview_CMTA` |
| `CMTATStellarSpecificationV<version>.pdf` | [docs/README.md](../README.md) | `coverpage_CMTA` |

## Requirements

The script runs on Linux and macOS, and tells you which program is missing:

| Program | Used for |
| --- | --- |
| Node.js 22 or later, with npm | Converting the Markdown. The packages are installed in `docs/script/pdf` on the first run, about 200 MB |
| Google Chrome or Chromium | Printing the pages |
| `qpdf` | Adding the cover page |
| `pdftotext` (poppler), optional | Checking that the cover page shows the right version |
| LibreOffice, optional | Exporting a cover page after you change it |

On Debian or Ubuntu, `sudo apt install qpdf poppler-utils` installs the two PDF tools. On macOS, use `brew install qpdf poppler`.

## Usage

From the root of the repository, give the release tag:

```bash
./docs/script/build_specification_pdf.sh v0.1.0
```

The links of the PDFs open the files of that tag on GitHub, so they work once the tag is published. Until the tag exists in your clone, the script prints a warning and still creates the PDFs.

If Chrome is not found, give its path:

```bash
CHROME=/path/to/chrome ./docs/script/build_specification_pdf.sh v0.1.0
```

## New version

1. Open the two `.odg` files of `docs/specification` with LibreOffice, then change the version and the date.
2. Update the names of the PDFs in [docs/README.md](../README.md).
3. Run the script with `--covers`, which exports the cover pages first:

   ```bash
   ./docs/script/build_specification_pdf.sh --covers v0.2.0
   ```

4. Look through the pages of both PDFs before you commit them.

## Files

`build_specification_pdf.sh` calls the other files, so you only need to run that one.

| File | Role |
| --- | --- |
| `build_specification_pdf.sh` | The script to run. The list of PDFs is at the top of the file |
| `convert_links_for_pdf.sh` | Makes the links of `docs/README.md` absolute, in a copy named `README_UPDATE.md` |
| `convert_links_for_pdf_root.sh` | Does the same for the root `README.md`, when run on its own |
| `pdf/render.mjs` | Turns the copy into a PDF, and checks its tables, diagrams, images and internal links |

The PDFs use the fonts installed on your computer, so the number of pages can differ slightly from one computer to another.
