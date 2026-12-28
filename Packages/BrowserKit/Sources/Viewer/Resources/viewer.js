// Koru's file viewer. Runs at document end in its own content world, wrapped by ViewerFeature with
// `RULES` (TextViewer.rulesJSON) and `LABELS` (localized button titles) in scope.
// On any page but the browser's own plain text view (a body holding one <pre>) it returns at once.
// Formatted views are built from the file's text only: page HTML is always escaped, and links
// keep only http, https, mailto and relative addresses.

function formatFor(type, path) {
  type = (type || '').split(';')[0].trim().toLowerCase();
  if (type === 'text/html' || type === 'application/xhtml+xml') return null;
  if (Object.hasOwn(RULES.mime, type)) return { kind: RULES.mime[type] };
  if (type.endsWith('+json')) return { kind: 'json' };
  const name = (path || '').split('/').pop();
  const dot = name.lastIndexOf('.');
  if (dot < 0) return null;
  const extension = name.slice(dot + 1).toLowerCase();
  const rule = Object.hasOwn(RULES.ext, extension) ? RULES.ext[extension] : null;
  return rule ? { kind: rule[0], language: rule[1] } : null;
}

function escapeHTML(text) {
  return text.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

// ---- Code ----

const KEYWORDS = {
  c: 'auto bool break case catch char class const constexpr continue default delete do double else enum explicit extern false float for friend goto if import include inline int long namespace new nil nullptr operator private protected public register return self short signed sizeof static struct switch template this throw true try typedef typename union unsigned using virtual void volatile while',
  csharp: 'abstract as async await base bool break case catch class const continue decimal default delegate do double else enum event false finally float for foreach get if in int interface internal is let long namespace new null object out override private protected public readonly record ref return sealed set static string struct switch this throw true try using var virtual void while yield',
  css: 'important inherit initial none auto',
  go: 'break case chan const continue default defer else fallthrough false for func go goto if import interface iota map nil package range return select struct switch true type var',
  java: 'abstract as boolean break byte case catch char class companion const continue data default do double else enum extends false final finally float for fun if implements import in instanceof int interface is long new null object override package private protected public return sealed short static super switch this throw throws true try val var void when while',
  javascript: 'as async await break case catch class const continue debugger default delete do else enum export extends false finally for from function if implements import in instanceof interface let new null of private protected public readonly return static super switch this throw true try type typeof undefined var void while with yield',
  php: 'abstract array as break case catch class const continue default do echo else elseif extends false final finally fn for foreach function global if implements include interface namespace new null private protected public require return static switch this throw true try use var while',
  python: 'and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return self True try while with yield',
  ruby: 'alias and begin break case class def defined do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield',
  rust: 'as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while',
  shell: 'case do done elif else esac export fi for function if in local return then until while',
  sql: 'add all alter and as asc between by case create delete desc distinct drop else end exists from group having in index inner insert into is join key left like limit not null on or order outer primary right select set table then union unique update values when where with',
  swift: 'actor any as associatedtype async await break case catch class continue default defer deinit do else enum extension fallthrough false fileprivate for func guard if import in init inout internal is let nil nonisolated open operator private protocol public repeat rethrows return self Self some static struct subscript super switch throw throws true try typealias var where while',
  yaml: 'true false null yes no on off',
};
const LINE_COMMENTS = { python: '#', ruby: '#', shell: '#', yaml: '#', sql: '--', php: '//|#', css: null };
const tokenizers = {};

function tokenizer(language) {
  if (tokenizers[language]) return tokenizers[language];
  const line = language in LINE_COMMENTS ? LINE_COMMENTS[language] : '//';
  const parts = [];
  if (!['python', 'ruby', 'shell', 'yaml'].includes(language)) parts.push('/\\*[\\s\\S]*?(?:\\*/|$)');
  if (line) parts.push('(?:' + line.split('|').map((m) => m.replace(/[/#-]/g, '\\$&')).join('|') + ')[^\\n]*');
  if (language === 'python') parts.push('"""[\\s\\S]*?(?:"""|$)', "'''[\\s\\S]*?(?:'''|$)");
  if (language === 'swift') parts.push('"""[\\s\\S]*?(?:"""|$)');
  parts.push('"(?:\\\\.|[^"\\\\\\n])*"?', "'(?:\\\\.|[^'\\\\\\n])*'?");
  if (language === 'javascript' || language === 'go' || language === 'shell') parts.push('`(?:\\\\[\\s\\S]|[^`\\\\])*`?');
  const source = '(' + parts.join('|') + ')|(\\b0[xX][\\da-fA-F_]+\\b|\\b\\d[\\d_]*(?:\\.\\d+)?(?:[eE][+-]?\\d+)?\\b)|([A-Za-z_$@][\\w$]*)';
  tokenizers[language] = { regex: new RegExp(source, 'g'), keywords: new Set(KEYWORDS[language].split(' ')) };
  return tokenizers[language];
}

// Code as HTML: comments, strings, numbers and keywords in spans, everything else escaped.
function highlight(code, language) {
  if (!language || !Object.hasOwn(KEYWORDS, language)) return escapeHTML(code);
  const { regex, keywords } = tokenizer(language);
  const caseless = language === 'sql';
  let html = '';
  let last = 0;
  regex.lastIndex = 0;
  for (let match = regex.exec(code); match; match = regex.exec(code)) {
    html += escapeHTML(code.slice(last, match.index));
    const [token, quoted, number, word] = match;
    let kind = null;
    if (quoted) kind = /^(\/\*|\/\/|#|--)/.test(quoted) ? 'kv-comment' : 'kv-string';
    else if (number) kind = 'kv-number';
    else if (word && keywords.has(caseless ? word.toLowerCase() : word)) kind = 'kv-keyword';
    else if (word && language === 'yaml' && code[regex.lastIndex] === ':') kind = 'kv-key';
    html += kind ? `<span class="${kind}">${escapeHTML(token)}</span>` : escapeHTML(token);
    last = regex.lastIndex;
    if (token.length === 0) regex.lastIndex++;
  }
  return html + escapeHTML(code.slice(last));
}

// A fence's language name (`py`, `swift`, `bash`) as one the highlighter knows.
function languageNamed(name) {
  name = (name || '').toLowerCase();
  if (Object.hasOwn(KEYWORDS, name)) return name;
  const rule = Object.hasOwn(RULES.ext, name) ? RULES.ext[name] : null;
  if (rule && rule[1]) return rule[1];
  const aliases = { typescript: 'javascript', json: 'javascript', console: 'shell', kotlin: 'java', cpp: 'c', objc: 'c', toml: 'yaml' };
  return Object.hasOwn(aliases, name) ? aliases[name] : null;
}

// ---- Markdown ----

// The address as the browser reads it, or null unless it's http, https, mailto or relative.
// Checked on the parsed URL, not the text: the parser drops leading control characters and
// tabs or line breaks anywhere, so "\u0001javascript:" is a javascript: address (JSB4-1).
function safeURL(url) {
  const trimmed = url.trim().replace(/^<|>$/g, '');
  let parsed;
  try { parsed = new URL(trimmed, document.baseURI); } catch { return null; }
  const explicit = /^[a-z][a-z0-9+.-]*:/i.test(trimmed);
  if (['http:', 'https:', 'mailto:'].includes(parsed.protocol)) return parsed.href;
  // A relative link stays on the file's own kind of address, like another file next to it.
  if (!explicit && parsed.protocol === location.protocol && parsed.protocol === 'file:') return parsed.href;
  return null;
}

function inline(text) {
  const kept = [];
  const keep = (html) => `\u0000${kept.push(html) - 1}\u0000`;
  let out = text.replace(/\u0000/g, '').replace(/(`+)([\s\S]*?[^`])\1(?!`)/g, (_, ticks, code) => keep(`<code>${escapeHTML(code.trim())}</code>`));
  out = out.replace(/\\([\\`*_{}[\]()#+\-.!|~<>])/g, (_, c) => keep(escapeHTML(c)));
  out = out.replace(/!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g, (all, alt, src) => {
    const url = safeURL(src);
    return url === null ? all : keep(`<img src="${escapeHTML(url)}" alt="${escapeHTML(alt)}">`);
  });
  out = out.replace(/\[([^\]]+)\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g, (all, label, href) => {
    const url = safeURL(href);
    return url === null ? all : keep(`<a href="${escapeHTML(url)}">`) + label + keep('</a>');
  });
  out = out.replace(/<((?:https?:\/\/|mailto:)[^\s>]+)>/g, (_, url) => keep(`<a href="${escapeHTML(url)}">${escapeHTML(url)}</a>`));
  out = escapeHTML(out)
    .replace(/(\*\*|__)(?=\S)([\s\S]*?\S)\1/g, '<strong>$2</strong>')
    .replace(/(^|[^\w*])([*_])(?=\S)([\s\S]*?\S)\2(?![\w*])/g, '$1<em>$3</em>')
    .replace(/~~(?=\S)([\s\S]*?\S)~~/g, '<del>$1</del>')
    .replace(/(?: {2,}|\\)\n/g, '<br>\n');
  return out.replace(/\u0000(\d+)\u0000/g, (_, index) => kept[Number(index)]);
}

const LIST_ITEM = /^( *)([-*+]|\d{1,9}[.)])( +|$)(.*)$/;
const TABLE_RULE = /^ *\|? *:?-+:? *(\| *:?-+:? *)*\|? *$/;
const BLOCK_START = /^ {0,3}(#{1,6}( |$)|```|~~~|>|([-*_])( *\3){2,} *$)/;

function cells(line) {
  return line.trim().replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map((cell) => cell.trim());
}

function slug(text, used) {
  let base = text.toLowerCase().replace(/<[^>]*>/g, '').replace(/&[a-z#0-9]+;/g, '').replace(/[^\w\- ]+/g, '').trim().replace(/ +/g, '-');
  let id = base || 'section';
  for (let n = 1; used.has(id); n++) id = `${base}-${n}`;
  used.add(id);
  return id;
}

function renderMarkdown(source, used = new Set()) {
  const lines = source.replace(/\r\n?/g, '\n').replace(/\t/g, '    ').split('\n');
  let html = '';
  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    let match;
    if (!line.trim()) { i++; continue; }
    if ((match = /^ {0,3}(`{3,}|~{3,})\s*([\w+#.-]*)/.exec(line))) {
      const fence = match[1];
      const body = [];
      for (i++; i < lines.length && !lines[i].trim().startsWith(fence); i++) body.push(lines[i]);
      i++;
      html += `<pre class="kv-code"><code>${highlight(body.join('\n'), languageNamed(match[2]))}</code></pre>`;
    } else if ((match = /^ {0,3}(#{1,6})(?: +(.*?))?(?: +#+)? *$/.exec(line))) {
      const content = inline(match[2] || '');
      html += `<h${match[1].length} id="${slug(content, used)}">${content}</h${match[1].length}>`;
      i++;
    } else if (/^ {0,3}([-*_])( *\1){2,} *$/.test(line)) {
      html += '<hr>';
      i++;
    } else if (/^ {0,3}>/.test(line)) {
      const quote = [];
      for (; i < lines.length && lines[i].trim() && (/^ {0,3}>/.test(lines[i]) || quote.length); i++) quote.push(lines[i].replace(/^ {0,3}> ?/, ''));
      html += `<blockquote>${renderMarkdown(quote.join('\n'), used)}</blockquote>`;
    } else if (line.includes('|') && i + 1 < lines.length && TABLE_RULE.test(lines[i + 1]) && lines[i + 1].includes('-')) {
      const align = cells(lines[i + 1]).map((c) => (c.endsWith(':') ? (c.startsWith(':') ? 'center' : 'right') : ''));
      const row = (tag, values) => '<tr>' + values.map((v, n) => `<${tag}${align[n] ? ` style="text-align:${align[n]}"` : ''}>${inline(v)}</${tag}>`).join('') + '</tr>';
      html += `<table><thead>${row('th', cells(line))}</thead><tbody>`;
      for (i += 2; i < lines.length && lines[i].includes('|') && lines[i].trim(); i++) html += row('td', cells(lines[i]));
      html += '</tbody></table>';
    } else if (LIST_ITEM.test(line)) {
      const indent = LIST_ITEM.exec(line)[1].length;
      const ordered = /\d/.test(LIST_ITEM.exec(line)[2]);
      const items = [];
      while (i < lines.length) {
        const item = LIST_ITEM.exec(lines[i]);
        if (item && item[1].length === indent && /\d/.test(item[2]) === ordered) {
          items.push([item[4]]);
          i++;
        } else if (items.length && (lines[i].startsWith(' '.repeat(indent + 2)) || (lines[i].trim() && !BLOCK_START.test(lines[i]) && !item && items[items.length - 1].at(-1).trim()))) {
          items[items.length - 1].push(lines[i].slice(Math.min(indent + 2, lines[i].search(/\S|$/))));
          i++;
        } else if (!lines[i].trim() && i + 1 < lines.length && (lines[i + 1].startsWith(' '.repeat(indent + 2)) || (LIST_ITEM.exec(lines[i + 1]) || [])[1]?.length === indent)) {
          items[items.length - 1].push('');
          i++;
        } else break;
      }
      const start = ordered ? parseInt(LIST_ITEM.exec(line)[2], 10) : 1;
      html += ordered ? `<ol${start !== 1 ? ` start="${start}"` : ''}>` : '<ul>';
      for (const item of items) {
        let text = item.join('\n');
        let box = '';
        const task = /^\[([ xX])\] /.exec(text);
        if (task) {
          box = `<input type="checkbox" disabled${task[1] === ' ' ? '' : ' checked'}> `;
          text = text.slice(4);
        }
        const inner = item.length === 1 || !item.some((l, n) => n > 0 && (LIST_ITEM.test(l) || !l.trim())) ? inline(text) : renderMarkdown(text, used);
        html += `<li${task ? ' class="kv-task"' : ''}>${box}${inner}</li>`;
      }
      html += ordered ? '</ol>' : '</ul>';
    } else if (/^ {4}/.test(line)) {
      const body = [];
      for (; i < lines.length && (/^ {4}/.test(lines[i]) || !lines[i].trim()); i++) body.push(lines[i].slice(4));
      while (body.length && !body[body.length - 1].trim()) body.pop();
      html += `<pre class="kv-code"><code>${escapeHTML(body.join('\n'))}</code></pre>`;
    } else {
      const paragraph = [line];
      let heading = 0;
      for (i++; i < lines.length && lines[i].trim(); i++) {
        const setext = /^ {0,3}(=+|-+) *$/.exec(lines[i]);
        if (setext) {
          heading = setext[1][0] === '=' ? 1 : 2;
          i++;
          break;
        }
        if (BLOCK_START.test(lines[i]) || (LIST_ITEM.test(lines[i]) && !/^ {4}/.test(lines[i]))) break;
        paragraph.push(lines[i]);
      }
      const content = inline(paragraph.join('\n'));
      if (heading) html += `<h${heading} id="${slug(content, used)}">${content}</h${heading}>`;
      else html += `<p>${content}</p>`;
    }
  }
  return html;
}

// A Markdown file: its YAML front matter, if any, as code, then the rest.
function renderMarkdownFile(text) {
  const front = /^---\r?\n([\s\S]*?)\r?\n---\r?\n/.exec(text);
  if (!front) return renderMarkdown(text);
  return `<pre class="kv-code"><code>${highlight(front[1], 'yaml')}</code></pre>` + renderMarkdown(text.slice(front[0].length));
}

// ---- CSV and TSV ----

// RFC 4180: quoted fields may hold the delimiter, line breaks and doubled quotes.
function parseDelimited(text, delimiter) {
  const rows = [];
  let row = [];
  let field = '';
  let quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (c === '"') quoted = false;
      else field += c;
    } else if (c === '"' && field === '') quoted = true;
    else if (c === delimiter) { row.push(field); field = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else field += c;
  }
  if (field !== '' || row.length) { row.push(field); rows.push(row); }
  return rows;
}

function table(rows) {
  const element = document.createElement('table');
  element.className = 'kv-grid';
  const width = rows.reduce((most, r) => Math.max(most, r.length), 0);
  rows.forEach((values, index) => {
    const tr = (index === 0 ? element.createTHead() : element.tBodies[0] || element.createTBody()).insertRow();
    for (let n = 0; n < width; n++) {
      const cell = document.createElement(index === 0 ? 'th' : 'td');
      cell.textContent = values[n] ?? '';
      if (index > 0 && /^-?[\d.,]+%?$/.test(cell.textContent)) cell.className = 'kv-numeric';
      tr.appendChild(cell);
    }
  });
  return element;
}

// ---- JSON ----

const CHUNK = 500;

function jsonValue(value) {
  const span = document.createElement('span');
  if (value === null) { span.className = 'kv-keyword'; span.textContent = 'null'; }
  else if (typeof value === 'string') {
    span.className = 'kv-string';
    if (/^https?:\/\/\S+$/.test(value)) {
      const link = document.createElement('a');
      link.href = value;
      link.textContent = JSON.stringify(value);
      span.appendChild(link);
    } else span.textContent = JSON.stringify(value);
  } else {
    span.className = typeof value === 'number' ? 'kv-number' : 'kv-keyword';
    span.textContent = String(value);
  }
  return span;
}

function jsonNode(key, value, depth) {
  const label = document.createElement('span');
  if (key !== null) {
    label.className = 'kv-key';
    label.textContent = typeof key === 'number' ? `${key}: ` : `${JSON.stringify(key)}: `;
  }
  if (value === null || typeof value !== 'object') {
    const row = document.createElement('div');
    row.className = 'kv-row';
    row.append(label, jsonValue(value));
    return row;
  }
  const isArray = Array.isArray(value);
  const keys = isArray ? value.map((_, n) => n) : Object.keys(value);
  const node = document.createElement('details');
  const summary = document.createElement('summary');
  const shape = document.createElement('span');
  shape.className = 'kv-shape';
  shape.textContent = isArray ? `[${keys.length}]` : `{${keys.length}}`;
  summary.append(label, shape);
  node.appendChild(summary);
  const children = document.createElement('div');
  children.className = 'kv-children';
  node.appendChild(children);
  let shown = 0;
  const showMore = () => {
    children.lastElementChild?.classList.contains('kv-more') && children.lastElementChild.remove();
    for (const k of keys.slice(shown, shown + CHUNK)) children.appendChild(jsonNode(k, value[k], depth + 1));
    shown = Math.min(keys.length, shown + CHUNK);
    if (shown < keys.length) {
      const more = document.createElement('button');
      more.className = 'kv-more';
      more.textContent = `${LABELS.more} (${keys.length - shown})`;
      more.addEventListener('click', showMore);
      children.appendChild(more);
    }
  };
  // Children are built when a node first opens, so a large file opens fast.
  node.addEventListener('toggle', () => { if (node.open && shown === 0) showMore(); });
  node.open = depth < 2;
  if (node.open) showMore();
  return node;
}

// ---- The page ----

const CSS = `
:root { color-scheme: light dark; --kv-fg: #1d1d1f; --kv-muted: #6e6e73; --kv-bg: #fff; --kv-panel: #f5f5f7; --kv-line: #d2d2d7;
  --kv-key: #9a3412; --kv-string: #c41a16; --kv-number: #1c00cf; --kv-keyword: #9b2393; --kv-comment: #707f8c; --kv-link: #0066cc; }
@media (prefers-color-scheme: dark) { :root { --kv-fg: #f5f5f7; --kv-muted: #a1a1a6; --kv-bg: #1e1e1e; --kv-panel: #2a2a2c; --kv-line: #3a3a3c;
  --kv-key: #fdba74; --kv-string: #fc6a5d; --kv-number: #d0bf69; --kv-keyword: #fc5fa3; --kv-comment: #7f8c98; --kv-link: #6cb4ff; } }
body.kv-on { margin: 0; background: var(--kv-bg); color: var(--kv-fg); font: 15px/1.6 -apple-system, system-ui, sans-serif; }
body.kv-on > pre { margin: 0; padding: 16px; }
.kv-bar { position: fixed; top: 10px; right: 14px; z-index: 2; }
.kv-bar button, .kv-more { font: 12px -apple-system, system-ui, sans-serif; color: var(--kv-fg); background: var(--kv-panel); border: 1px solid var(--kv-line); border-radius: 6px; padding: 3px 10px; cursor: pointer; }
.kv-view { padding: 16px 24px 48px; }
.kv-markdown { max-width: 860px; margin: 0 auto; }
.kv-markdown h1, .kv-markdown h2 { border-bottom: 1px solid var(--kv-line); padding-bottom: .3em; }
.kv-markdown a, .kv-json a { color: var(--kv-link); }
.kv-markdown img { max-width: 100%; }
.kv-markdown code { font: 13px ui-monospace, SFMono-Regular, Menlo, monospace; background: var(--kv-panel); border-radius: 4px; padding: .1em .3em; }
.kv-markdown pre code { background: none; padding: 0; }
.kv-markdown blockquote { margin: 0; padding: 0 1em; color: var(--kv-muted); border-left: 4px solid var(--kv-line); }
.kv-markdown table, .kv-grid { border-collapse: collapse; }
.kv-markdown th, .kv-markdown td, .kv-grid th, .kv-grid td { border: 1px solid var(--kv-line); padding: 4px 10px; vertical-align: top; }
.kv-markdown .kv-task { list-style: none; }
.kv-markdown li > p { margin: 0; }
.kv-code { font: 13px/1.5 ui-monospace, SFMono-Regular, Menlo, monospace; background: var(--kv-panel); border-radius: 8px; padding: 12px 16px; overflow: auto; tab-size: 4; }
.kv-view > .kv-code { background: none; margin: 0; padding: 0; white-space: pre-wrap; word-wrap: break-word; }
.kv-grid { font-size: 13px; }
.kv-grid th { position: sticky; top: 0; background: var(--kv-panel); text-align: left; }
.kv-grid tr:nth-child(even) td { background: var(--kv-panel); }
.kv-grid .kv-numeric { text-align: right; font-variant-numeric: tabular-nums; }
.kv-json { font: 13px/1.6 ui-monospace, SFMono-Regular, Menlo, monospace; }
.kv-json summary { cursor: pointer; }
.kv-json .kv-row { padding-left: 1.1em; }
.kv-children { padding-left: 1.4em; border-left: 1px solid var(--kv-line); margin-left: .3em; }
.kv-shape { color: var(--kv-muted); }
.kv-more { margin: 4px 0 4px 1.1em; }
.kv-key { color: var(--kv-key); } .kv-string { color: var(--kv-string); } .kv-number { color: var(--kv-number); }
.kv-keyword { color: var(--kv-keyword); } .kv-comment { color: var(--kv-comment); font-style: italic; }
`;

function addStyles() {
  try {
    // A built style sheet, so a file whose Content-Security-Policy refuses inline styles still gets them.
    const sheet = new CSSStyleSheet();
    sheet.replaceSync(CSS);
    document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
  } catch {
    const style = document.createElement('style');
    style.textContent = CSS;
    document.head.appendChild(style);
  }
}

function render(format, text) {
  const view = document.createElement('div');
  view.className = 'kv-view';
  if (format.kind === 'markdown') {
    view.classList.add('kv-markdown');
    view.innerHTML = renderMarkdownFile(text);
  } else if (format.kind === 'json') {
    view.classList.add('kv-json');
    view.appendChild(jsonNode(null, JSON.parse(text), 0));
  } else if (format.kind === 'csv' || format.kind === 'tsv') {
    const rows = parseDelimited(text, format.kind === 'csv' ? ',' : '\t');
    if (!rows.length) return null;
    view.appendChild(table(rows));
  } else {
    const pre = document.createElement('pre');
    pre.className = 'kv-code';
    pre.innerHTML = highlight(text, format.language);
    view.appendChild(pre);
  }
  return view;
}

function start() {
  if (typeof document === 'undefined') return;
  const type = document.contentType;
  if (type === 'text/html' || globalThis.__koruViewer) return;
  const body = document.body;
  const pre = body && body.childElementCount === 1 ? body.firstElementChild : null;
  if (!pre || pre.tagName !== 'PRE') return;
  let path = location.pathname;
  try { path = decodeURIComponent(path); } catch { /* keep it encoded */ }
  const format = formatFor(type, path);
  if (!format) return;
  const text = pre.textContent;
  if (text.length > RULES.max) return;
  let view;
  try {
    view = render(format, text);
  } catch {
    return; // Not what its name says (JSON that doesn't parse): the raw text stays.
  }
  if (!view) return;
  addStyles();
  const bar = document.createElement('div');
  bar.className = 'kv-bar';
  const button = document.createElement('button');
  bar.appendChild(button);
  let raw = false;
  const show = (showRaw) => {
    raw = showRaw;
    pre.hidden = !raw;
    view.hidden = raw;
    button.textContent = raw ? LABELS.formatted : LABELS.raw;
    return raw ? 'raw' : 'formatted';
  };
  button.addEventListener('click', () => show(!raw));
  body.classList.add('kv-on');
  body.append(bar, view);
  show(false);
  if (location.hash) document.getElementById(location.hash.slice(1))?.scrollIntoView();
  globalThis.__koruViewer = { toggleRaw: () => show(!raw) };
}

start();
