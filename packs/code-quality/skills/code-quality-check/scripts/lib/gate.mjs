// gate.mjs: runs the repository's own gate commands from its standards block, in five modes.
//   hook    after an agent edits one file: format it, lint it; silent on success, at most 20 lines
//           on failure (exit 2, which Claude Code shows to the agent). Off when the AGENTS.md /
//           CLAUDE.md note says "Authoring checks: off" or the repository has no rules file.
//   quick   after each step while writing code: format check, lint and types on files changed
//           since --base (no tests, no OpenAPI); exit 1 on failure.
//   staged  pre-commit: format check, lint, types, migrations, OpenAPI and other gates on staged files.
//   changed CI: the same plus tests, on files changed since --base. Gates that take {files} check
//           only those; whole-project gates (types, tests) check everything.
//   all     debt report over the whole project: counts per gate, worst files and rules; never fails.
// Patterns: the modes, which files belong to which key and how a missing tool says so are tables
// (data).
// A missing tool is reported as "not run", never as a pass. Tool output is never passed on: only
// the files it names are shown (tool-output.mjs: a file that exists, with its line and column).

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { GENERATED_PATH, UsageError, printable, safeRead, unreadable } from './common.mjs';
import { changedNames, repoRoot, resolveBase, stagedNames, trackedNames, tryGit } from './changes.mjs';
import { RULES_FILE, DATABASES, readStandards } from './standards.mjs';
import { blockEditedSince, notDefaultBlock } from './standards-sync.mjs';
import { MIGRATION_PATH } from './db.mjs';
import { namedPlaces, outputLines, outside, placeText, plainText, realPath } from './tool-output.mjs';

// The gate modes (data): the gates each runs, how long one tool may take, whether it needs --base,
// where its files come from and what they are called, and whether it reports existing problems
// instead of blocking. check.mjs builds its flags and help text from this table.
export const GATE_MODES = {
  hook: { gates: ['format', 'lint'], timeoutMs: 60_000 },
  quick: { gates: ['format_check', 'lint', 'types'], timeoutMs: 300_000, needsBase: true, files: changedNames, noun: 'changed file' },
  staged: { gates: ['format_check', 'lint', 'types', 'migrations', 'openapi', 'other'], timeoutMs: 300_000, files: stagedNames, noun: 'staged file' },
  changed: {
    gates: ['format_check', 'lint', 'types', 'tests', 'migrations', 'openapi', 'other'],
    timeoutMs: 900_000, needsBase: true, files: changedNames, noun: 'changed file', openapiAlways: true,
  },
  all: { gates: ['format_check', 'lint', 'types', 'migrations', 'openapi', 'other'], timeoutMs: 600_000, files: trackedNames, report: true, wholeProject: true, defaultGuard: true },
};
// Gates whose keys are names, not languages: each runs once, over every file in play.
const NAMED_GATES = ['other'];
const KEY_FILES = {
  python: (p) => /\.pyi?$/.test(p),
  typescript: (p) => /\.[cm]?[jt]sx?$/.test(p),
  postgres: (p) => /\.sql$/i.test(p) && MIGRATION_PATH.test(p),
  mysql: (p) => /\.sql$/i.test(p) && MIGRATION_PATH.test(p),
};
// When a string gate runs: CI always checks the OpenAPI spec (it may regenerate it); elsewhere
// only when a spec file is involved.
const OPENAPI_FILE = /(^|\/)openapi\.(json|ya?ml)$/;
const STRING_GATE_RUNS = { openapi: (mode, files) => GATE_MODES[mode].openapiAlways || files.some((f) => OPENAPI_FILE.test(f)) };
const HOOK_LINES = 20;
const GATE_LINES = 40;
// One `sh -c` argument must stay under the system limit (Linux: 128 KB), so long file lists are
// split into batches of at most this many characters.
const ARG_BUDGET = 100_000;
const AUTHORING_OFF = /^Authoring checks:\s*off\s*$/m;
const NOT_FOUND = 127;
// How a tool behind a wrapper says it is missing (uv, npx, npm exec): the wrapper's exit code is
// not 127, so its message decides.
const MISSING_TOOL = [/Failed to spawn/, /canceled due to missing packages/, /could not determine executable to run/, /^npm (?:error|ERR!) (?:code E)?404\b/];

const TOOL_NOT_FOUND = "tool not found (install the project's dev dependencies)";
const NPM_WARN = /^npm (?:warn|WARN)\b/;

const quote = (p) => `'${p.replace(/'/g, `'\\''`)}'`;
// A relative path that starts with "-" would reach the tool as an option.
const asArg = (p) => quote(p.startsWith('-') ? `./${p}` : p);

function batches(files) {
  const out = [[]];
  let size = 0;
  for (const f of files) {
    const n = Buffer.byteLength(asArg(f)) + 1;
    if (size + n > ARG_BUDGET && out[out.length - 1].length) { out.push([]); size = 0; }
    out[out.length - 1].push(f);
    size += n;
  }
  return out;
}

// One command per batch. Over the whole project a language gate gets "." (the tool walks the
// tree); a database gate always gets its file list, since migration linters take files.
// [{ cmd, reads, whole }] per batch: `reads` is what the tool reads from disk, the batch's own
// files with {files}, else every file of the gate's kind; `whole` marks a gate that walks the
// project (no {files}, or "."), so any file of its kind may be read. A {files} command with no
// files left does not run.
function expand(cmd, files, wholeLanguage) {
  if (!cmd.includes('{files}')) return [{ cmd, reads: files, whole: true }];
  if (!files.length) return [];
  if (wholeLanguage) return [{ cmd: cmd.replaceAll('{files}', () => asArg('.')), reads: files, whole: true }];
  return batches(files).map((batch) => ({ cmd: cmd.replaceAll('{files}', () => batch.map(asArg).join(' ')), reads: batch, whole: false }));
}

// [{ gate, key, cmd, reads, whole }] to run for this mode over these files (in "all" mode: every
// tracked file); `all` (generated files too) decides whether a string gate such as openapi runs.
// `deleted` are files the change removes: no arguments, but a language with only deletions still
// runs its whole-project gates (a deleted module may be imported elsewhere).
export function planGates(std, mode, { files, all = files, deleted = [] }) {
  const out = [];
  for (const gate of GATE_MODES[mode].gates) {
    const spec = std.gates?.[gate];
    if (!spec) continue;
    if (typeof spec === 'string') {
      if (STRING_GATE_RUNS[gate] && !STRING_GATE_RUNS[gate](mode, all)) continue;
      expand(spec, files, false).forEach((job) => out.push({ gate, key: '', ...job }));
      continue;
    }
    for (const [key, cmd] of Object.entries(spec)) {
      const ofKey = (names) => (NAMED_GATES.includes(gate) ? names : names.filter((f) => KEY_FILES[key]?.(f)));
      const mine = ofKey(files);
      if (!mine.length && !ofKey(deleted).length) continue;
      expand(cmd, mine, GATE_MODES[mode].wholeProject && !DATABASES.includes(key)).forEach((job) => out.push({ gate, key, ...job }));
    }
  }
  return out;
}


// A gate command is the repository's own, so it does not receive environment variables that are
// named like credentials (a lint or test command has no use for a cloud key or a GitHub token).
// A variable a gate does need is named in CODE_QUALITY_GATE_ENV (comma-separated) and passed on.
// KEY counts as a whole word of the name (STRIPE_KEY, not KEYBOARD_LAYOUT); AUTHOR is not AUTH
// (GIT_AUTHOR_NAME), but AUTHORIZATION is; GOPRIVATE is a list of module paths, and a Go command
// without it asks the public proxy for them.
const SECRET_NAME = /TOKEN|SECRET|PASSWORD|PASSWD|PASSPHRASE|CREDENTIAL|(?:^|_)KEY(?:_|$)|API_?KEY|ACCESS_?KEY|PRIVATE_?KEY|AUTH(?!OR(?!I[SZ]))/i;
function gateEnv() {
  const keep = new Set((process.env.CODE_QUALITY_GATE_ENV || '').split(',').map((name) => name.trim()).filter(Boolean));
  return Object.fromEntries(Object.entries(process.env).filter(([name]) => keep.has(name) || !SECRET_NAME.test(name)));
}

// `out` is the tool's raw output, used only to count problems; anything shown goes through
// shownLines(). A wrapper says a tool is missing on the first line of its error output.
function runOne(cmd, repo, mode) {
  // CODE_QUALITY_GATE_TIMEOUT_MS lowers the limit, for a test of a tool that hangs.
  const timeout = Number(process.env.CODE_QUALITY_GATE_TIMEOUT_MS) || GATE_MODES[mode].timeoutMs;
  const r = spawnSync('sh', ['-c', cmd], { cwd: repo, env: gateEnv(), encoding: 'utf8', timeout, maxBuffer: 64 * 1024 * 1024 });
  const out = plainText(`${r.stdout || ''}${r.stderr || ''}`);
  if (r.error && r.error.code === 'ETIMEDOUT') return { status: 'not run', reason: 'timed out', out: '' };
  if (r.error && r.error.code === 'ENOBUFS') return { status: 'fail', out: `${out}\n(output cut at 64 MB)` };
  if (r.error) return { status: 'not run', reason: `could not start (${r.error.code || r.error.message})`, out: '' };
  if (r.status === 0) return { status: 'pass', out };
  if (r.status === NOT_FOUND) return { status: 'not run', reason: TOOL_NOT_FOUND, out };
  const firstError = outputLines(r.stderr || '').find((l) => !NPM_WARN.test(l)) || '';
  if (MISSING_TOOL.some((re) => re.test(firstError))) return { status: 'not run', reason: TOOL_NOT_FOUND, out };
  return { status: 'fail', out };
}

// A tool's output is never passed on: it may quote source lines, and those can hold credentials.
// Only the places namedPlaces() finds in it are shown (file, line, column), plus a count of
// the lines left out; the person runs the gate's command to read the rest.
// At most `room` lines: the places that fit, then one note counting every line left out (the
// places cut by the cap, and the lines that named none).
function shownLines(repo, out, room) {
  const hits = namedPlaces(repo, out);
  const total = outputLines(out).length;
  if (!total) return ["(the tool printed nothing: run the gate's command to see why it failed)"];
  let keep = Math.min(hits.length, room);
  if (total > keep && keep >= room) keep = Math.max(0, room - 1);
  const rows = hits.slice(0, keep).map(placeText);
  const left = total - keep;
  return left > 0 ? [...rows, `(${plural(left, 'more line')} not shown: run the gate's command to read them)`] : rows;
}

const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
const label = ({ gate, key }) => (key ? `${gate} (${key})` : gate);

// A failed or missing gate as lines, at most `cap` of them with the heading.
function problemLines(repo, job, result, cap) {
  if (result.status === 'not run') return [`not run: ${label(job)}: ${result.reason}`];
  return [`${label(job)} failed:`, ...shownLines(repo, result.out, cap - 1)];
}

const isFile = (p) => { try { return fs.statSync(p).isFile(); } catch { return false; } };

function authoringOff(repo) {
  // Read as ordinary files only: a link cannot switch the checks off (or be read at all).
  return ['AGENTS.md', 'CLAUDE.md'].some((f) => AUTHORING_OFF.test(safeRead(repo, f) ?? ''));
}

// The hook's message for an invalid block: the first errors that fit, then how many more there are.
function invalidBlockLines(errors) {
  const room = HOOK_LINES - 2;
  const shown = errors.slice(0, errors.length > room ? room - 1 : room);
  const more = errors.length - shown.length;
  return [`code-quality gate: ${RULES_FILE} standards block is invalid:`, ...shown.map((e) => `  - ${e}`), ...(more ? [`  (${plural(more, 'more error')}: run node check.mjs standards)`] : [])];
}

// stdin: Claude Code PostToolUse JSON. Returns { code, stderr }.
export function hookGate(repo, stdinText) {
  if (unreadable(repo, RULES_FILE) === 'missing' || authoringOff(repo)) return { code: 0, stderr: '' };
  let file;
  try { file = JSON.parse(stdinText || '{}').tool_input?.file_path; } catch { return { code: 2, stderr: 'code-quality gate: hook input is not JSON' }; }
  if (typeof file !== 'string' || !file) return { code: 0, stderr: '' };
  // Compared by real paths: the repository and the edited file may be named through a link.
  const rel = path.relative(realPath(repo), realPath(path.resolve(repo, file)));
  // Only a file that exists inside the repository is checked, and named.
  if (!rel || outside(rel) || !isFile(path.resolve(repo, file)) || GENERATED_PATH.test(rel.split(path.sep).join('/'))) return { code: 0, stderr: '' };
  // The hook runs by itself on every edit, so it runs only the block the default branch already
  // has. Paused, it runs nothing and exits 0 (one line for a person; quick reports it too).
  // The block compared is the one read below: the project's own, which may be a folder inside
  // the repository.
  const top = tryGit(path.resolve(repo), ['rev-parse', '--show-toplevel']);
  const paused = top
    ? notDefaultBlock(top, path.posix.join(path.relative(realPath(top), realPath(repo)).split(path.sep).join('/'), RULES_FILE))
    : 'this folder is not a git repository, so there is no default branch to compare the standards block with';
  if (paused) return { code: 0, stderr: `code-quality gate: paused, nothing was run: ${paused}` };
  const { standards, errors } = readStandards(repo);
  if (errors.length) return { code: 2, stderr: invalidBlockLines(errors).join('\n') };
  const failed = [];
  for (const job of planGates(standards, 'hook', { files: [rel] })) {
    const result = runOne(job.cmd, repo, 'hook');
    if (result.status !== 'pass') failed.push({ job, result });
  }
  if (!failed.length) return { code: 0, stderr: '' };
  // The heading takes one line; each failed gate gets an equal share of the rest, so its note fits.
  const share = Math.max(2, Math.floor((HOOK_LINES - 1) / failed.length));
  const lines = failed.flatMap(({ job, result }) => problemLines(repo, job, result, share));
  return { code: 2, stderr: [`code-quality gate: ${printable(rel)}`, ...lines].slice(0, HOOK_LINES).join('\n') };
}

function loadOrThrow(repo) {
  const { standards, errors } = readStandards(repo);
  // The errors are fixed words (standards.mjs), so they can be passed on.
  if (errors.length) throw new UsageError(`${RULES_FILE} standards block is invalid: ${errors.join('; ')}`);
  return standards;
}

// The gates read files from disk, so with unstaged edits they would check the working copy, not
// what is committed. Hook managers that stash first (pre-commit.com) never get here.
function partlyStagedLines(refused) {
  if (!refused.length) return [];
  return [
    `not checked: ${plural(refused.length, 'file')} with unstaged edits too: ${refused.slice(0, 10).map(printable).join(', ')}`,
    'The gates read files from disk, so they would check your working copy, not what you commit.',
    'Stage the rest (git add) or set it aside (git stash --keep-index), then commit again.',
    '',
  ];
}

// A gate that walks the whole project reads every tracked file, staged or not; with unstaged edits
// it would check the working copy, not what is committed.
function wholeProjectLines(job, behind) {
  return [
    `not run: ${label(job)} reads the whole project, and ${plural(behind.length, 'tracked file')} with unstaged edits would be read as they are in your working copy, not as committed: ${behind.slice(0, 10).map(printable).join(', ')}`,
    'Stage the rest (git add) or set it aside (git stash --keep-index), then commit again.',
    '',
  ];
}

// Run a mode's gates over files; any failure or missing tool gives exit 1. Returns { code, text }.
// A partly staged file that any planned gate reads, by name or as part of the whole project, is
// refused and left out, since the gate would read its working copy; a whole-project gate does not
// run while tracked files outside the commit have unstaged edits (`unstaged`). Untracked files
// are a note only.
function blockingGate({ root, files, all = files, partly = [], deleted = [], unstaged = [], untracked = 0 }, mode, what) {
  const standards = loadOrThrow(root);
  const read = new Set(planGates(standards, mode, { files, all, deleted }).flatMap((job) => job.reads));
  const refused = partly.filter((f) => read.has(f));
  const checked = files.filter((f) => !refused.includes(f));
  const lines = partlyStagedLines(refused);
  let failed = 0;
  let wholeRan = false;
  for (const job of planGates(standards, mode, { files: checked, all, deleted })) {
    const behind = job.whole ? unstaged.filter((f) => !KEY_FILES[job.key] || KEY_FILES[job.key](f)) : [];
    if (behind.length) { failed += 1; lines.push(...wholeProjectLines(job, behind)); continue; }
    wholeRan = wholeRan || job.whole;
    const result = runOne(job.cmd, root, mode);
    if (result.status === 'pass') continue;
    failed += 1;
    lines.push(...problemLines(root, job, result, GATE_LINES), '');
  }
  const head = `code-quality gate (${mode}) · ${plural(all.length + deleted.length, what)}`;
  const note = untracked && wholeRan ? [`note: untracked files exist (${untracked}); a whole-project gate reads them, so they are checked though not committed.`] : [];
  if (!failed && !refused.length) return { code: 0, text: [`${head} · all gates passed`, ...note].join('\n') };
  const tail = failed ? [`${plural(failed, 'gate')} failed or not run: fix them, then try again.`] : [];
  return { code: 1, text: [head, '', ...lines, ...tail, ...note].join('\n').trimEnd() };
}


// How often each file is named, most named first.
function tally(places) {
  const counts = new Map();
  for (const p of places) counts.set(p.file, (counts.get(p.file) || 0) + 1);
  return [...counts].sort((a, b) => b[1] - a[1]);
}

function debtSection(repo, job, result) {
  if (result.status === 'pass') return [`${label(job)}: clean`];
  if (result.status === 'not run') return [`${label(job)}: not run (${result.reason})`];
  const places = namedPlaces(repo, result.out);
  if (!places.length) return [`${label(job)}: failed, and its output names no file of the repository (${plural(outputLines(result.out).length, 'line')} of output not shown)`];
  const files = tally(places);
  return [
    `${label(job)}: failed · ${plural(places.length, 'place')} named in ${plural(files.length, 'file')}`,
    ...files.slice(0, 10).map(([f, n]) => `   ${String(n).padStart(4)}  ${f}`),
  ];
}

// Debt report over the whole project. Always { code: 0 }.
function reportGate({ root, files, all }, mode) {
  const standards = loadOrThrow(root);
  const lines = [`code-quality gate (--${mode}) · existing problems, report only: fixing is optional`, ''];
  for (const job of planGates(standards, mode, { files, all })) lines.push(...debtSection(root, job, runOne(job.cmd, root, mode)));
  return { code: 0, text: lines.join('\n') };
}

// When the change under check edits the standards block, the gates would run the change's own
// commands (standards-sync.mjs): they do not run until a person has read the edit and says so.
// Why the block is not run in this mode, or null when it may be. A mode with --base compares with
// that base; the whole-project report has none and compares with the default branch.
function untrustedBlock(row, repo, base) {
  const root = repoRoot(repo);
  if (row.needsBase) return blockEditedSince(root, resolveBase(root, base).commit) ? `this change edits the standards block of ${RULES_FILE} (the commands the gates run, and the limits), or adds that file` : null;
  return row.defaultGuard ? notDefaultBlock(root) : null;
}
// Only the value 1 means yes: a variable set to 0 or false to turn it off must not turn it on.
const trustedByEnv = () => process.env.CODE_QUALITY_TRUST_RULES === '1';
const untrustedLines = (why) => [
  `not run: ${why}.`,
  'The gates would run commands that the change itself wrote, with your access.',
  `Read the edit first (git diff <base> -- ${RULES_FILE}). If it is yours, or you accept it, run again with --trust-rules (or CODE_QUALITY_TRUST_RULES=1).`,
];

/** Runs a mode other than hook, as its GATE_MODES row says: its files, and report or block. */
export function runMode(mode, repo, base, { trustRules = false } = {}) {
  const row = GATE_MODES[mode];
  const why = trustRules || trustedByEnv() ? null : untrustedBlock(row, repo, base);
  if (why) return { code: 1, text: [`code-quality gate (${mode})`, '', ...untrustedLines(why)].join('\n') };
  const names = row.files(repo, base);
  return row.report ? reportGate(names, mode) : blockingGate(names, mode, row.noun);
}
