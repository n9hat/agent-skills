// standards.mjs: reads the standards block (```yaml under "## Standards") of a repository's
// code-quality-rules.md, parses it and validates it. The block is a strict YAML subset: nested
// maps by two-space indentation, plain or quoted scalars, flow lists and maps ([a, b], {k: v}),
// block lists of plain values, and # comments. Anything else is refused with its line number, so
// a team never gets a silently different reading. Allowed values are tables (data): a new
// language, guide or formatter is a new row.

import { UsageError, safeRead, unreadable } from './common.mjs';

// Error messages give a line number or an entry's position and the reason, never the text of the
// block: a gate command can hold a credential that no pattern recognises. Only names from the
// fixed lists below are ever printed.
export const RULES_FILE = 'code-quality-rules.md';
// The version of the standards this pack ships (the template's block carries the same value).
export const PACK_STANDARDS_VERSION = '1.0.0';
export const LANGUAGES = ['python', 'typescript'];
export const FRAMEWORKS = ['fastapi', 'nestjs', 'express', 'react'];
export const DATABASES = ['postgres', 'mysql'];
export const GUIDES = ['python', 'fastapi', 'typescript', 'nestjs', 'express', 'react', 'database'];
export const GATES = ['format', 'format_check', 'lint', 'types', 'tests', 'migrations', 'openapi', 'other'];
// `other` holds named gates the block has no slot for: security, IaC, architecture rules, or the
// checks of a language the pack has no guide for.
const OTHER_GATE_NAME = /^[a-z][\w-]{0,23}$/;
const FORMATTERS = { python: ['ruff-format', 'black'], typescript: ['prettier', 'biome'] };
const LIMITS = ['function_lines', 'params', 'complexity', 'file_lines', 'nesting'];
const DOCSTRINGS = { python: ['google', 'numpy', 'sphinx'], typescript: ['tsdoc', 'jsdoc'], required_for: ['public', 'all'] };
const TYPE_CHECKS = { python: ['pyright-strict', 'pyright-standard', 'mypy-strict', 'mypy'], typescript: ['tsc-strict', 'tsc'] };
const TOP_KEYS = ['standards_version', 'languages', 'frameworks', 'databases', 'limits', 'naming', 'docstrings', 'formatter', 'type_check', 'gates', 'file_map', 'coverage'];
const REQUIRED = ['standards_version', 'languages', 'limits', 'formatter', 'gates', 'file_map'];

export class StandardsError extends Error {}

// --- Parsing -------------------------------------------------------------------------------

// The text after the first unquoted " #" (or a leading #) is a comment.
function stripComment(s) {
  let quote = null;
  for (let i = 0; i < s.length; i += 1) {
    const ch = s[i];
    if (quote) { if (ch === '\\' && quote === '"') i += 1; else if (ch === quote) quote = null; continue; }
    if (ch === '"' || ch === "'") quote = ch;
    else if (ch === '#' && (i === 0 || /\s/.test(s[i - 1]))) return s.slice(0, i).trimEnd();
  }
  return s.trimEnd();
}

// A quoted scalar as YAML reads it: \" and \\ in double quotes, '' in single quotes; any other
// backslash is kept as written. Text after the closing quote is refused, not run into the value.
function quoted(s, line) {
  const q = s[0];
  let out = '';
  let i = 1;
  for (; i < s.length; i += 1) {
    const ch = s[i];
    if (q === '"' && ch === '\\' && (s[i + 1] === '"' || s[i + 1] === '\\')) { out += s[i + 1]; i += 1; continue; }
    if (q === "'" && ch === "'" && s[i + 1] === "'") { out += "'"; i += 1; continue; }
    if (ch === q) break;
    out += ch;
  }
  if (i >= s.length) throw new StandardsError(`line ${line}: unclosed ${q}`);
  if (s.slice(i + 1).trim()) throw new StandardsError(`line ${line}: unexpected text after the value`);
  return out;
}

function scalar(raw, line) {
  const s = raw.trim();
  if (s[0] === '"' || s[0] === "'") return quoted(s, line);
  if (/^[|>&*!%@`]/.test(s) || s === '---') throw new StandardsError(`line ${line}: a value starting with | > & * ! % @ \` or --- is not supported in the standards block (anchors, tags and multi-line strings are left out)`);
  if (/^-?\d+$/.test(s)) return Number(s);
  if (s === 'true' || s === 'false') return s === 'true';
  return s;
}

// Recursive descent over a flow value: [a, b], {k: v}, nested, quote-aware.
function flow(text, line) {
  let i = 0;
  const skip = () => { while (/\s/.test(text[i] ?? '')) i += 1; };
  const token = (stops) => {
    const start = i;
    let quote = null;
    while (i < text.length) {
      const ch = text[i];
      if (quote) { if (ch === '\\' && quote === '"') i += 1; else if (ch === quote) quote = null; } else if (ch === '"' || ch === "'") quote = ch; else if (stops.includes(ch)) break;
      i += 1;
    }
    return text.slice(start, i);
  };
  const value = (stops) => {
    skip();
    if (text[i] === '[') return seq();
    if (text[i] === '{') return map();
    return scalar(token(stops), line);
  };
  function seq() {
    i += 1; const out = []; skip();
    if (text[i] === ']') { i += 1; return out; }
    for (;;) {
      out.push(value(',]')); skip();
      if (text[i] === ',') { i += 1; continue; }
      if (text[i] === ']') { i += 1; return out; }
      throw new StandardsError(`line ${line}: unclosed [`);
    }
  }
  function map() {
    i += 1; const out = Object.create(null); skip();
    if (text[i] === '}') { i += 1; return out; }
    for (;;) {
      skip();
      const key = scalar(token(':,}'), line);
      if (text[i] !== ':') throw new StandardsError(`line ${line}: expected "key: value"`);
      if (key in out) throw new StandardsError(`line ${line}: a key is given twice`);
      i += 1;
      out[key] = value(',}'); skip();
      if (text[i] === ',') { i += 1; continue; }
      if (text[i] === '}') { i += 1; return out; }
      throw new StandardsError(`line ${line}: unclosed {`);
    }
  }
  const out = value('');
  skip();
  if (i < text.length) throw new StandardsError(`line ${line}: unexpected text after the value`);
  return out;
}

const KEY_LINE = /^("[^"]*"|'[^']*'|[A-Za-z0-9_.\-/]+)\s*:(?:\s+(.*))?$/;
const parseValue = (raw, line) => (/^[[{]/.test(raw) ? flow(raw, line) : scalar(raw, line));

// lines: [{ n, indent, text }] with comments and blank lines removed.
function parseNode(lines, start, indent) {
  if (lines[start].text.startsWith('- ') || lines[start].text === '-') return parseList(lines, start, indent);
  const out = Object.create(null);
  let i = start;
  while (i < lines.length && lines[i].indent === indent) {
    const { n, text } = lines[i];
    const m = KEY_LINE.exec(text);
    if (!m) throw new StandardsError(`line ${n}: expected "key: value"${text.startsWith('-') ? ' (a list cannot follow keys at the same level)' : ''}`);
    const key = scalar(m[1], n);
    if (key in out) throw new StandardsError(`line ${n}: a key is given twice`);
    if (m[2] !== undefined) { out[key] = parseValue(m[2], n); i += 1; continue; }
    if (i + 1 >= lines.length || lines[i + 1].indent <= indent) { out[key] = null; i += 1; continue; }
    const child = parseNode(lines, i + 1, lines[i + 1].indent);
    out[key] = child.value;
    i = child.next;
  }
  if (i < lines.length && lines[i].indent > indent) throw new StandardsError(`line ${lines[i].n}: unexpected indentation`);
  return { value: out, next: i };
}

function parseList(lines, start, indent) {
  const out = [];
  let i = start;
  while (i < lines.length && lines[i].indent === indent && lines[i].text.startsWith('-')) {
    const { n, text } = lines[i];
    const item = text.slice(1).trim();
    if (!item || KEY_LINE.test(item) || /^[[{]/.test(item)) throw new StandardsError(`line ${n}: a list item must be a plain value; lists of maps are not supported (use the flow form {key: value})`);
    out.push(scalar(item, n));
    i += 1;
  }
  return { value: out, next: i };
}

export function parseBlock(text, firstLine = 1) {
  const lines = [];
  text.split('\n').forEach((raw, idx) => {
    const n = firstLine + idx;
    const lead = /^[ \t]*/.exec(raw)[0];
    if (lead.includes('\t')) throw new StandardsError(`line ${n}: indent with spaces, not a tab`);
    const body = stripComment(raw.slice(lead.length));
    if (body) lines.push({ n, indent: lead.length, text: body });
  });
  if (!lines.length) return {};
  if (lines[0].indent !== 0) throw new StandardsError(`line ${lines[0].n}: the block must start at the left margin`);
  const { value, next } = parseNode(lines, 0, 0);
  if (next < lines.length) throw new StandardsError(`line ${lines[next].n}: unexpected text after a complete value`);
  return value;
}

// The ```yaml fence under "## Standards"; firstLine is the file line of the block's first line.
export function extractBlock(markdown) {
  // A checkout with CRLF line ends (Windows, core.autocrlf) holds the same block.
  const lines = markdown.replace(/\r\n/g, '\n').split('\n');
  const heading = lines.findIndex((l) => /^##\s+Standards\s*$/.test(l));
  if (heading < 0) return null;
  const open = lines.findIndex((l, i) => i > heading && /^```ya?ml\s*$/.test(l));
  const nextHeading = lines.findIndex((l, i) => i > heading && /^##\s/.test(l));
  if (open < 0 || (nextHeading >= 0 && open > nextHeading)) return null;
  const close = lines.findIndex((l, i) => i > open && /^```\s*$/.test(l));
  if (close < 0) throw new StandardsError(`line ${open + 1}: the standards block is never closed with \`\`\``);
  return { text: lines.slice(open + 1, close).join('\n'), firstLine: open + 2 };
}

// --- Validation ----------------------------------------------------------------------------

export const isMap = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const isList = Array.isArray;
const oneOf = (allowed) => `must be one of ${allowed.join(', ')}`;

function checkList(errors, key, value, allowed) {
  if (value === undefined) return;
  if (!isList(value)) { errors.push(`${key} must be a list`); return; }
  if (value.some((v) => !allowed.includes(v))) errors.push(`${key}: an entry ${oneOf(allowed)}`);
}

function checkChoices(errors, key, value, choices) {
  if (value === undefined) return;
  if (!isMap(value)) { errors.push(`${key} must be a map`); return; }
  for (const [k, v] of Object.entries(value)) {
    if (!Object.prototype.hasOwnProperty.call(choices, k)) errors.push(`${key}: a key ${oneOf(Object.keys(choices))}`);
    else if (!choices[k].includes(v)) errors.push(`${key}.${k} ${oneOf(choices[k])}`);
  }
}

function checkLimits(errors, limits) {
  if (!isMap(limits)) { errors.push('limits must be a map'); return; }
  for (const [k, v] of Object.entries(limits)) {
    if (!LIMITS.includes(k)) errors.push(`limits: a key ${oneOf(LIMITS)}`);
    else if (!Number.isInteger(v) || v <= 0) errors.push(`limits.${k} must be a positive whole number`);
  }
}

function checkOtherGates(errors, other) {
  if (!isMap(other)) { errors.push('gates.other must be a map of name → command'); return; }
  Object.entries(other).forEach(([name, cmd], i) => {
    if (!OTHER_GATE_NAME.test(name)) errors.push(`gates.other entry ${i + 1}: a name must be a plain lower-case name of up to 24 characters (letters, digits, - or _)`);
    else if (typeof cmd !== 'string' || !cmd.trim()) errors.push(`gates.other entry ${i + 1} must be a command`);
  });
}

function checkGates(errors, gates) {
  if (!isMap(gates)) { errors.push('gates must be a map'); return; }
  const keys = [...LANGUAGES, ...DATABASES];
  for (const [gate, cmd] of Object.entries(gates)) {
    if (!GATES.includes(gate)) errors.push(`gates: a key ${oneOf(GATES)}`);
    else if (gate === 'other') checkOtherGates(errors, cmd);
    else if (isMap(cmd)) {
      Object.entries(cmd).forEach(([k, v], i) => {
        if (!keys.includes(k)) errors.push(`gates.${gate} entry ${i + 1}: a key ${oneOf(keys)}`);
        else if (typeof v !== 'string' || !v.trim()) errors.push(`gates.${gate}.${k} must be a command`);
      });
    } else if (typeof cmd !== 'string' || !cmd.trim()) errors.push(`gates.${gate} must be a command or a map of commands`);
  }
}

function checkFileMap(errors, fileMap) {
  if (!isMap(fileMap)) { errors.push('file_map must be a map of glob → guides'); return; }
  Object.values(fileMap).forEach((guides, i) => checkList(errors, `file_map entry ${i + 1}`, guides, GUIDES));
}

const NOT_SHOWN = '(command not shown)';
const mapStrings = (v, note) => {
  if (typeof v === 'string') return note;
  if (isList(v)) return v.map((x) => mapStrings(x, note));
  return isMap(v) ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, mapStrings(x, note)])) : v;
};

// Keys of free-text maps are text the block supplied: only the fixed names of the standards stay,
// any other key is shown by its position ("entry 2").
// A file pattern is printed only when it looks like a glob: short lower-case path parts and a wildcard.
export const GLOB_SHAPE = /^(?:(?:\*\*|\*|[a-z_-]{1,16})\/)*(?:\*\*|\*|\*\.[a-z0-9]{1,5}|\*\.\{[a-z0-9,]{1,30}\}|[a-z_-]{1,16}(?:\.[a-z0-9]{1,5})?)$/;
const FIXED_KEYS = [...LANGUAGES, ...DATABASES, 'db', 'tables', 'pk', 'fk', 'constraints'];
function positionKeys(v, keep = (k) => FIXED_KEYS.includes(k)) {
  if (isList(v)) return v.map((x) => positionKeys(x, keep));
  if (!isMap(v)) return v;
  return Object.fromEntries(Object.entries(v).map(([k, x], i) => [keep(k) ? k : `entry ${i + 1}`, positionKeys(x, keep)]));
}

/**
 * The block as it may be shared: every gate command and every free-text value is replaced by a
 * fixed note, since a command can hold a credential, and the keys of free-text maps by their
 * position. The gates are still listed by their keys.
 */
export function shareableStandards(std) {
  const out = { ...std };
  if ('gates' in out) out.gates = mapStrings(out.gates, NOT_SHOWN);
  for (const k of ['naming', 'coverage']) if (k in out) out[k] = positionKeys(mapStrings(out[k], '(value not shown)'));
  if ('file_map' in out) out.file_map = positionKeys(out.file_map, (k) => GLOB_SHAPE.test(k) && /[*{]/.test(k));
  return out;
}

export function validate(std) {
  if (!isMap(std)) return ['the standards block must be a map of keys'];
  const errors = [];
  if (Object.keys(std).some((k) => !TOP_KEYS.includes(k))) errors.push(`a top-level key ${oneOf(TOP_KEYS)}`);
  REQUIRED.filter((k) => !(k in std)).forEach((k) => errors.push(`missing key: ${k}`));
  if ('standards_version' in std && !/^\d+\.\d+\.\d+$/.test(String(std.standards_version))) errors.push('standards_version must look like 1.2.3');
  checkList(errors, 'languages', std.languages, LANGUAGES);
  checkList(errors, 'frameworks', std.frameworks, FRAMEWORKS);
  checkList(errors, 'databases', std.databases, DATABASES);
  if ('limits' in std) checkLimits(errors, std.limits);
  checkChoices(errors, 'formatter', std.formatter, FORMATTERS);
  checkChoices(errors, 'docstrings', std.docstrings, DOCSTRINGS);
  checkChoices(errors, 'type_check', std.type_check, TYPE_CHECKS);
  if ('gates' in std) checkGates(errors, std.gates);
  if ('file_map' in std) checkFileMap(errors, std.file_map);
  for (const k of ['naming', 'coverage']) if (k in std && !isMap(std[k])) errors.push(`${k} must be a map`);
  return errors;
}

// --- Reading -------------------------------------------------------------------------------

// { standards, errors }: errors holds parse or validation problems; a missing file or block is a
// UsageError (the caller cannot run, exit 2), never an empty standards object.
export function readStandards(repo) {
  const why = unreadable(repo, RULES_FILE);
  if (why === 'missing') throw new UsageError(`no ${RULES_FILE} in the repository (run /code-quality-rules to write one)`);
  // The block holds the commands the gates run, so it is never read through a link.
  if (why) throw new UsageError(`${RULES_FILE} is ${why} (a link, a device or a very large file is not read); make it an ordinary file`);
  try {
    const block = extractBlock(safeRead(repo, RULES_FILE) ?? '');
    if (!block) throw new UsageError(`${RULES_FILE} has no \`\`\`yaml block under "## Standards"`);
    const standards = parseBlock(block.text, block.firstLine);
    return { standards, errors: validate(standards) };
  } catch (err) {
    if (err instanceof StandardsError) return { standards: null, errors: [err.message] };
    throw err;
  }
}
