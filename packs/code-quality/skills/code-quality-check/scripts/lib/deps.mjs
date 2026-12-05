// deps.mjs: did a manifest's dependencies change without its lockfile (DEP-LOCKFILE-STALE)?
// Imports are not read: whether an import is declared depends on how each language resolves
// modules (path aliases, type-only packages, local packages), which only its own tool knows. A
// change to source code is named under NOT CHECKED with the tool that does check it.

import fs from 'node:fs';
import path from 'node:path';
import { finding, safeRead } from './common.mjs';
import { tryGit } from './changes.mjs';

const LOCKS = {
  'package.json': ['package-lock.json', 'npm-shrinkwrap.json', 'yarn.lock', 'pnpm-lock.yaml', 'bun.lockb', 'bun.lock'],
  'pyproject.toml': ['uv.lock', 'poetry.lock', 'pdm.lock'],
  Pipfile: ['Pipfile.lock'],
  'go.mod': ['go.sum'],
  'Cargo.toml': ['Cargo.lock'],
  Gemfile: ['Gemfile.lock'],
  'composer.json': ['composer.lock'],
};
// Every key that changes what the lockfile resolves (data).
const JSON_DEP_KEYS = ['dependencies', 'devDependencies', 'peerDependencies', 'optionalDependencies', 'bundleDependencies', 'bundledDependencies',
  'overrides', 'resolutions', 'pnpm', 'workspaces', 'require', 'require-dev'];

function jsonDeps(text) {
  try {
    // No text: the manifest is not in the base, which is the same as one with no dependencies.
    const j = text.trim() ? JSON.parse(text) : {};
    return JSON.stringify(JSON_DEP_KEYS.map((k) => j[k] || {}));
  } catch { return text; }
}

// Dependency lines of TOML / go.mod / Gemfile manifests: anything inside a section or block
// whose name mentions dependencies, a Pipfile's [packages] and [dev-packages], plus single-line
// require/gem entries.
function textDeps(text) {
  const keep = [];
  let section = false;
  let block = false;
  for (const line of text.split('\n').map((l) => l.trim())) {
    const header = /^\[+([^\]]+)\]+$/.exec(line);
    if (header) { section = /dependencies|dependency-groups|^(dev-)?packages$/i.test(header[1].trim()); block = false; continue; }
    const opens = /^(require\s*\(|[\w-]*dependencies\s*=\s*\[)/i.test(line);
    if (opens && !/[)\]]\s*$/.test(line)) block = true;
    if (line && (section || block || opens || /^(require|gem)\s/.test(line))) keep.push(line);
    if (block && !opens && /^[)\]]/.test(line)) block = false;
  }
  return keep.join('\n');
}

function depFingerprint(file, text) {
  return file.endsWith('.json') ? jsonDeps(text) : textDeps(text);
}

function staleLockfiles({ root, base, changes, changedPaths: changed }, scope) {
  const out = [];
  for (const c of changes.filter((ch) => !ch.deleted && LOCKS[path.basename(ch.path)])) {
    const name = path.basename(c.path);
    const dir = path.dirname(c.path);
    // The lockfiles beside the manifest are its own; the root ones count only when it has none (a workspace).
    const exists = (l) => fs.existsSync(path.join(root, l));
    const beside = LOCKS[name].map((l) => path.normalize(path.join(dir, l))).filter(exists);
    const present = beside.length ? beside : LOCKS[name].filter(exists);
    if (!present.length || present.some((l) => changed.has(l))) continue;
    const before = tryGit(root, ['show', `${base.commit}:${c.oldPath || c.path}`]) || '';
    const after = safeRead(root, c.path);
    if (after === null) { scope.notChecked.add('a manifest that is not a regular file (a link, for example) or is too large: it is not read'); continue; }
    if (depFingerprint(name, before) !== depFingerprint(name, after)) {
      out.push(finding('amber', 'DEP-LOCKFILE-STALE', c.path, `Dependencies changed but ${present[0]} did not`));
    }
  }
  return out;
}

// The tool that checks a language's imports against its manifest (data).
const IMPORT_TOOLS = [
  { ext: /\.([cm]?[jt]sx?|vue|svelte)$/, name: 'JavaScript/TypeScript', tool: 'a dependency checker such as knip or depcheck' },
  { ext: /\.py$/, name: 'Python', tool: 'a dependency checker such as deptry' },
  { ext: /\.go$/, name: 'Go', tool: 'go mod tidy && go build ./...' },
  { ext: /\.(java|kt|kts)$/, name: 'Java/Kotlin', tool: 'the Maven or Gradle build' },
  { ext: /\.rs$/, name: 'Rust', tool: 'cargo check' },
  { ext: /\.cs$/, name: 'C#', tool: 'dotnet build' },
  { ext: /\.rb$/, name: 'Ruby', tool: 'bundle check' },
  { ext: /\.php$/, name: 'PHP', tool: 'composer validate && composer install --dry-run' },
];

// scope: { notChecked: Set of what could not be checked, ran: Set of rule IDs that were checked }.
export function deps(set, scope) {
  const { changes } = set;
  for (const lang of IMPORT_TOOLS) {
    if (changes.some((c) => !c.deleted && lang.ext.test(c.path))) scope.notChecked.add(`${lang.name} imports against the manifest (run ${lang.tool})`);
  }
  scope.ran.add('DEP-LOCKFILE-STALE');
  return staleLockfiles(set, scope);
}
