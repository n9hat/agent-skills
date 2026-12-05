// standards-sync.mjs: the repository's other files checked against the standards block: the agent
// note's file map, tool settings that restate a limit, and the notice for quick when the standards
// are older than the pack's or invalid. Messages name only fixed words, counts and numbers.

import { safeRead, unreadable } from './common.mjs';
import { defaultBranch, tryGit } from './changes.mjs';
import { GLOB_SHAPE, GUIDES, PACK_STANDARDS_VERSION, RULES_FILE, StandardsError, extractBlock, isMap, readStandards } from './standards.mjs';

// --- Whose commands the gates would run --------------------------------------------------------

// The gates run the commands in the standards block. When the block on disk is not the one a
// commit already has (the change edits it, or adds the rules file), those commands are the
// change's own, and the change may be someone else's branch.
// `file` is the rules file whose commands would run, as a path from the repository root (the
// project may be a folder inside the repository).
export function blockEditedSince(root, commit, file = RULES_FILE) {
  return blockOf(tryGit(root, ['show', `${commit}:${file}`])) !== blockOf(safeRead(root, file));
}
// A block that cannot be read as one (its fence is never closed) is the same only when the whole
// file is; readStandards() then says what is wrong with it.
function blockOf(text) {
  if (text === null) return null;
  try { return extractBlock(text)?.text.trim() ?? null; } catch (err) {
    if (err instanceof StandardsError) return `not a block: ${text}`;
    throw err;
  }
}

// The after-edit hook and the whole-project report have no --base, so they compare with where
// this branch left the default branch (on the default branch itself: its last commit). Why the
// block is not run, or null when it may be.
export function notDefaultBlock(root, file = RULES_FILE) {
  const ref = defaultBranch(root);
  if (!ref) return 'there is no default branch to compare the standards block with (git remote set-head origin -a, or a branch named main)';
  const commit = tryGit(root, ['merge-base', ref, 'HEAD']) || tryGit(root, ['rev-parse', `${ref}^{commit}`]);
  return blockEditedSince(root, commit, file) ? `the standards block of ${RULES_FILE} is not the one the default branch has; it runs again once that edit is on the default branch` : null;
}
const HOOK_INSTALLED = /gate --hook/;

// --- The agent note's file map ---------------------------------------------------------------

const NOTE = /<!-- code-quality:begin -->([\s\S]*?)<!-- code-quality:end -->/;
const MAP_LINE = /^\s*-\s+`([^`]+)`:\s+(.+?)\s*$/;
const AGENT_FILES = ['AGENTS.md', 'CLAUDE.md'];
const guideSet = (list) => [...list].map((g) => g.replace(/\.md$/, '')).sort().join(', ');
// A guide is named only when it is a known guide: other text on a note line is never printed.
const shownGuides = (set) => (set === undefined ? 'missing' : set.split(', ').map((g) => (GUIDES.includes(g) ? g : 'an unknown guide')).join(', '));

function notedMap(blockText) {
  const noted = new Map();
  for (const line of blockText.split('\n')) {
    const m = MAP_LINE.exec(line);
    if (m) noted.set(m[1], guideSet(m[2].split(/,\s*/)));
  }
  return noted;
}

// The note in AGENTS.md / CLAUDE.md lists file patterns and guides generated from file_map; this
// pins the two together, so a hand edit to either shows up instead of drifting.
export function noteMapErrors(repo, fileMap) {
  const wanted = new Map(Object.entries(fileMap ?? {}).map(([glob, list]) => [glob, guideSet(list)]));
  const errors = [];
  for (const name of AGENT_FILES) {
    const text = safeRead(repo, name);
    if (text === null) continue;
    const block = NOTE.exec(text);
    if (!block) continue;
    const noted = notedMap(block[1]);
    for (const glob of [...new Set([...noted.keys(), ...wanted.keys()])].sort()) {
      if (noted.get(glob) !== wanted.get(glob)) {
        const shownGlob = GLOB_SHAPE.test(glob) && /[*{]/.test(glob) ? glob : 'a pattern';
        errors.push(`${name}: the note's line for ${shownGlob} (${shownGuides(noted.get(glob))}) differs from file_map (${shownGuides(wanted.get(glob))}); re-run /code-quality-rules to regenerate the note`);
      }
    }
  }
  return errors;
}

// --- Tool settings that restate a limit -------------------------------------------------------

// Where a tool's configuration repeats one of the block's limits (data): the file, the setting's
// name and pattern, and the limit. The presets read their numbers from the block when set up; a
// later edit to either side shows up here instead of drifting. Ruff's max-statements counts
// statements, not lines, so it is not compared with limits.function_lines.
const ESLINT_CONFIGS = ['eslint.config.mjs', 'eslint.config.js', 'eslint.config.cjs', 'eslint.config.ts'];
const LIMIT_SETTINGS = [
  { file: 'pyproject.toml', name: 'max-args', sep: ' = ', re: /^\s*max-args\s*=\s*(\d+)/m, limit: 'params' },
  { file: 'pyproject.toml', name: 'max-complexity', sep: ' = ', re: /^\s*max-complexity\s*=\s*(\d+)/m, limit: 'complexity' },
  ...ESLINT_CONFIGS.flatMap((file) => [
    { file, name: 'functionLines', sep: ': ', re: /\bfunctionLines:\s*(\d+)/, limit: 'function_lines' },
    { file, name: 'params', sep: ': ', re: /\bparams:\s*(\d+)/, limit: 'params' },
    { file, name: 'complexity', sep: ': ', re: /\bcomplexity:\s*(\d+)/, limit: 'complexity' },
    { file, name: 'fileLines', sep: ': ', re: /\bfileLines:\s*(\d+)/, limit: 'file_lines' },
    { file, name: 'nesting', sep: ': ', re: /\bnesting:\s*(\d+)/, limit: 'nesting' },
    { file, name: 'max-params', sep: ': ', re: /["']max-params["']\s*:\s*\[\s*["'](?:error|warn)["']\s*,\s*(\d+)/, limit: 'params' },
  ]),
];

export function limitSettingErrors(repo, limits) {
  const errors = [];
  const texts = new Map();
  for (const s of LIMIT_SETTINGS) {
    if (!isMap(limits) || !(s.limit in limits)) continue;
    if (!texts.has(s.file)) texts.set(s.file, safeRead(repo, s.file));
    const m = texts.get(s.file) && s.re.exec(texts.get(s.file));
    if (m && Number(m[1]) !== limits[s.limit]) {
      errors.push(`${s.file}: ${s.name}${s.sep}${m[1]} differs from limits.${s.limit} (${limits[s.limit]}); make them the same, keeping the stricter value`);
    }
  }
  return errors;
}


const older = (a, b) => {
  const [x, y] = [a, b].map((v) => String(v).split('.').map(Number));
  for (let i = 0; i < 3; i += 1) if (x[i] !== y[i]) return x[i] < y[i];
  return false;
};

// One line for quick when the repository's standards are older than the pack's or invalid;
// null when there is nothing to say (including no rules file at all).
export function standardsNotice(repo) {
  if (unreadable(repo, RULES_FILE) === 'missing') return null;
  let result;
  try { result = readStandards(repo); } catch (err) { return `STANDARDS: ${err.message}`; }
  if (result.errors.length) return `STANDARDS: the standards block in ${RULES_FILE} is invalid (node check.mjs standards lists why)`;
  // The hook itself stays quiet when it is paused, so quick is where a person learns of it.
  const paused = HOOK_INSTALLED.test(safeRead(repo, '.claude/settings.json') ?? '') && notDefaultBlock(repo);
  if (paused) return `STANDARDS: the after-edit hook is paused: ${paused}`;
  if (noteMapErrors(repo, result.standards.file_map).length) return 'STANDARDS: the AGENTS.md / CLAUDE.md note no longer matches file_map (node check.mjs standards lists why)';
  if (limitSettingErrors(repo, result.standards.limits).length) return 'STANDARDS: a tool setting restates a limit with another value (node check.mjs standards lists why)';
  const v = result.standards.standards_version;
  return older(v, PACK_STANDARDS_VERSION) ? `STANDARDS: this repository follows standards ${v}; the pack has ${PACK_STANDARDS_VERSION}. Run /code-quality-rules to update.` : null;
}
