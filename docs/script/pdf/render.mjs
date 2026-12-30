// Render a Markdown file (tables, code, local images, Mermaid diagrams) to an A4
// PDF with headless Chrome, then check that every table and diagram was drawn.
//
// Usage: node render.mjs <input.md> <output.pdf> [portrait|landscape]
//
// Chrome or Chromium is searched in the usual places. Set the CHROME environment
// variable to the path of the program to use another one.
//
// Exit code: 0 when every check passed, 1 otherwise.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Marked } from 'marked';

const [input, output, orientation = 'portrait'] = process.argv.slice(2);
if (!input || !output || !['portrait', 'landscape'].includes(orientation)) {
  console.error('Usage: node render.mjs <input.md> <output.pdf> [portrait|landscape]');
  process.exit(1);
}

function findChrome() {
  const candidates = process.env.CHROME
    ? [process.env.CHROME]
    : [
        'google-chrome',
        'google-chrome-stable',
        'chromium',
        'chromium-browser',
        '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
        '/Applications/Chromium.app/Contents/MacOS/Chromium',
      ];
  for (const candidate of candidates) {
    if (spawnSync(candidate, ['--version'], { stdio: 'ignore' }).status === 0) return candidate;
  }
  console.error(
    process.env.CHROME
      ? `Error: cannot run the program named by CHROME: ${process.env.CHROME}`
      : 'Error: Google Chrome or Chromium not found. Install it, or set CHROME to its path.',
  );
  return process.exit(1);
}

const chrome = findChrome();
const problems = [];

// ---- Markdown to HTML ----------------------------------------------------------

const escapeHtml = (s) =>
  s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

const IMAGE_TYPES = {
  '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
  '.gif': 'image/gif', '.svg': 'image/svg+xml', '.webp': 'image/webp',
};

let expectedTables = 0;
let expectedDiagrams = 0;

// The anchor GitHub gives to a heading, so that the table of contents works.
const slugs = new Map();
function slug(text) {
  const base = text.toLowerCase().trim().replace(/[^\p{L}\p{M}\p{N}_\- ]/gu, '').replace(/ /g, '-');
  const count = slugs.get(base) ?? 0;
  slugs.set(base, count + 1);
  return count === 0 ? base : `${base}-${count}`;
}

// The text of a heading without its Markdown marks.
function plainText(tokens) {
  return tokens
    .map((t) => (t.tokens ? plainText(t.tokens) : t.type === 'html' ? '' : (t.text ?? '')))
    .join('');
}

const marked = new Marked({
  gfm: true,
  walkTokens(token) {
    if (token.type === 'table') expectedTables += 1;
    if (token.type === 'code' && token.lang === 'mermaid') expectedDiagrams += 1;
    if (token.type === 'link' && !/^(https?:|mailto:|#)/.test(token.href)) {
      console.log(`Warning: link that does not work in a PDF: ${token.href}`);
    }
    if (token.type === 'image' && !/^(https?:|data:)/.test(token.href)) {
      const file = path.resolve(path.dirname(input), decodeURI(token.href));
      const type = IMAGE_TYPES[path.extname(file).toLowerCase()];
      if (type && fs.existsSync(file)) {
        token.href = `data:${type};base64,${fs.readFileSync(file).toString('base64')}`;
      } else {
        problems.push(`image not found, or of an unknown type: ${token.href}`);
      }
    }
  },
  renderer: {
    heading({ tokens, depth }) {
      const id = escapeHtml(slug(plainText(tokens)));
      return `<h${depth} id="${id}">${this.parser.parseInline(tokens)}</h${depth}>\n`;
    },
    // An address or a hash may break anywhere. A long path or identifier breaks after a
    // separator or before a capital: without a break point, a wide table makes Chrome
    // shrink every page.
    codespan({ text }) {
      const long = /[0-9a-zA-Z]{30,}/.test(text) ? ' class="long"' : '';
      const html = text
        .split(/(\S{20,})/)
        .map((part, i) => (i % 2 ? part.split(/(?<=[/_.:(,-])(?=\w)|(?<=[a-z])(?=[A-Z])/).map(escapeHtml).join('<wbr>') : escapeHtml(part)))
        .join('');
      return `<code${long}>${html}</code>`;
    },
    code({ text, lang }) {
      return lang === 'mermaid' ? `<div class="diagram">${escapeHtml(text)}</div>\n` : false;
    },
  },
});

const source = fs.readFileSync(input, 'utf8');
// A collapsed section would stay closed on paper.
const body = marked.parse(source).replace(/<details(?![^>]*\bopen\b)/g, '<details open');
const title = escapeHtml((source.match(/^# (.*)$/m) ?? ['', path.basename(input, '.md')])[1]);

const ids = new Set([...body.matchAll(/ id="([^"]*)"/g)].map((m) => m[1]));
for (const [, anchor] of body.matchAll(/ href="#([^"]*)"/g)) {
  if (!ids.has(anchor) && !ids.has(decodeURIComponent(anchor))) {
    problems.push(`no heading for the link #${anchor}`);
  }
}

// Width between the margins of the page.
const textWidth = orientation === 'landscape' ? '261mm' : '174mm';

const css = `
@page { size: A4 ${orientation}; margin: 18mm; }
body { font-family: "Open Sans", "Noto Sans", "Liberation Sans", Arial, sans-serif; font-size: 9.5pt; line-height: 1.5; color: #333; }
h1, h2, h3, h4 { color: #222; break-after: avoid; }
h1 { font-size: 18pt; margin: 0 0 8pt; }
h2 { font-size: 14pt; margin: 16pt 0 6pt; padding-bottom: 2pt; border-bottom: 1px solid #ccd; }
h3 { font-size: 11.5pt; margin: 12pt 0 4pt; }
h4 { font-size: 10pt; margin: 10pt 0 4pt; }
p, li { orphans: 3; widows: 3; }
a { color: #2a7ab8; text-decoration: none; overflow-wrap: anywhere; }
table { border-collapse: collapse; width: 100%; margin: 6pt 0 10pt; font-size: 8pt; }
th, td { border: 1px solid #c8ccd4; padding: 3pt 4pt; vertical-align: top; text-align: left; }
th { background: #eef2f8; }
tr { break-inside: avoid; }
code { font-family: "DejaVu Sans Mono", Menlo, Consolas, monospace; font-size: 0.88em; background: #f3f4f6; padding: 0 2px; overflow-wrap: break-word; }
code.long { overflow-wrap: anywhere; word-break: break-all; }
pre { background: #f6f8fa; padding: 6pt; font-size: 8pt; white-space: pre-wrap; break-inside: avoid; }
pre code { background: none; }
blockquote { border-left: 3px solid #c8ccd4; margin: 6pt 0; padding: 0 8pt; color: #444; }
img { max-width: 100%; height: auto; max-height: ${orientation === 'landscape' ? 150 : 230}mm; }
.diagram { margin: 8pt 0 12pt; text-align: center; break-inside: avoid; }
.diagram svg { max-width: 100% !important; height: auto; max-height: ${orientation === 'landscape' ? 150 : 230}mm; }
`;

const draw = `
// Mermaid 12 changed its defaults: labels wrap at 120 px, which makes the text of a diagram smaller,
// and its new layout can place a label over a box. These values keep the layout of Mermaid 11.
const labels = { wrappingWidth: 200, minNodeWidth: 0 };
mermaid.initialize({ startOnLoad: false, theme: 'default', look: 'classic', layout: 'dagre', securityLevel: 'strict',
  flowchart: { ...labels, useMaxWidth: true, curve: 'basis' }, state: labels, class: labels });
(async () => {
  let n = 0;
  for (const element of document.querySelectorAll('.diagram')) {
    try {
      const { svg } = await mermaid.render('mermaid-' + n++, element.textContent);
      element.innerHTML = svg;
      element.dataset.state = 'drawn';
    } catch (error) {
      element.textContent = String(error.message);
      element.dataset.state = 'failed';
    }
  }
  // Keep a short cell, such as the identifier "T-1", on one line.
  for (const cell of document.querySelectorAll('td')) {
    if (cell.textContent.trim().length <= 5) cell.style.whiteSpace = 'nowrap';
  }
  // Chrome shrinks the pages, or cuts the table, when a table is wider than the text.
  document.body.style.margin = '0';
  document.body.style.width = '${textWidth}';
  for (const table of document.querySelectorAll('table')) {
    if (table.getBoundingClientRect().width > document.body.getBoundingClientRect().width + 1) {
      table.dataset.wide = table.querySelector('td')?.textContent.trim().slice(0, 40) ?? '';
    }
  }
})();`;

const here = path.dirname(fileURLToPath(import.meta.url));
const mermaid = pathToFileURL(path.join(here, 'node_modules', 'mermaid', 'dist', 'mermaid.min.js')).href;
const html = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>${title}</title><style>${css}</style></head>
<body>${body}<script src="${mermaid}"></script><script>${draw}</script></body></html>`;

// ---- HTML to PDF ---------------------------------------------------------------

const pdf = path.resolve(output);
// Beside the output, not in /tmp: a Chromium installed by snap has its own /tmp.
const work = fs.mkdtempSync(path.join(path.dirname(pdf), 'render-'));
let dom;
try {
  const page = path.join(work, 'page.html');
  fs.writeFileSync(page, html);
  const run = (name, ...options) => {
    const result = spawnSync(
      chrome,
      [
        '--headless=new', '--disable-gpu', '--no-first-run', '--virtual-time-budget=30000',
        `--user-data-dir=${path.join(work, name)}`, ...options, pathToFileURL(page).href,
      ],
      { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, timeout: 120000 },
    );
    if (result.status !== 0) throw new Error(`Chrome failed: ${result.error ?? result.stderr}`);
    return result.stdout;
  };
  const printed = path.join(work, 'page.pdf');
  run('print', '--no-pdf-header-footer', '--generate-pdf-document-outline', `--print-to-pdf=${printed}`);
  if (!fs.existsSync(printed)) throw new Error('Chrome did not write the PDF');
  // The same page again, this time to read what was drawn.
  dom = run('check', '--dump-dom').split('<script')[0];
  fs.copyFileSync(printed, pdf);
} catch (error) {
  problems.push(error.message);
} finally {
  // Only the temporary folder created above.
  fs.rmSync(work, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}

// ---- Checks --------------------------------------------------------------------

if (dom !== undefined) {
  const tables = (dom.match(/<table/g) ?? []).length;
  const diagrams = (dom.match(/data-state="drawn"/g) ?? []).length;
  console.log(`Tables: ${tables} of ${expectedTables}. Diagrams: ${diagrams} of ${expectedDiagrams}.`);
  if (tables !== expectedTables) problems.push('a table is missing');
  if (diagrams !== expectedDiagrams) problems.push('a diagram is missing');
  for (const [, text] of dom.matchAll(/data-state="failed"[^>]*>([^<]*)/g)) problems.push(`Mermaid: ${text}`);
  // Mermaid draws this text when a label starts like a Markdown list ("1. text").
  for (const [, text] of dom.matchAll(/data-wide="([^"]*)"/g)) {
    console.log(`Warning: table wider than the page, first cell "${text}"`);
  }
  if (dom.includes('Unsupported markdown')) problems.push('a diagram label starts like a Markdown list');
}

for (const problem of problems) console.error(`Error: ${problem}`);
process.exit(problems.length ? 1 : 0);
