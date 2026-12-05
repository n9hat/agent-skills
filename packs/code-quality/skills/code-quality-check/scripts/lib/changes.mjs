// changes.mjs: the change set to check: the diff against the merge base with the base
// branch (committed and uncommitted work) plus untracked files.

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { GENERATED_PATH, SKIP_PATH, UsageError } from './common.mjs';

const GIT_MAX_BUFFER = 256 * 1024 * 1024;
const MAX_UNTRACKED_BYTES = 1024 * 1024;
// CODE_QUALITY_GIT_TIMEOUT_MS lowers it, for a test of a git that hangs.
const GIT_TIMEOUT_MS = Number(process.env.CODE_QUALITY_GIT_TIMEOUT_MS) || 60 * 1000;

export function git(repo, args) {
  // Pin the settings that change diff output, so a user's git config cannot shift the paths.
  const pinned = ['-c', 'core.quotepath=off', '-c', 'diff.noprefix=false', '-c', 'diff.mnemonicPrefix=false', '-c', 'diff.srcPrefix=a/', '-c', 'diff.dstPrefix=b/'];
  return execFileSync('git', ['-C', repo, ...pinned, ...args], {
    encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: GIT_MAX_BUFFER, timeout: GIT_TIMEOUT_MS,
  });
}

// null when git answers "no"; a missing or hanging git is not a "no", so it stops the run.
export function tryGit(repo, args) {
  try {
    return git(repo, args).trim();
  } catch (err) {
    if (err.code === 'ENOENT') throw new UsageError('git is not installed (or not on PATH)');
    if (err.code === 'ETIMEDOUT') throw new UsageError('git timed out');
    if (err.signal) throw new UsageError('git was stopped by a signal');
    return null;
  }
}

export function repoRoot(dir) {
  const root = tryGit(path.resolve(dir), ['rev-parse', '--show-toplevel']);
  if (!root) throw new UsageError('not a git repository (the folder given by --repo, or the current one)');
  return root;
}

// Where the default branch may be, as full ref names: git reads a bare "main" as a tag of that
// name before the branch, and a tag comes with the clone (it may be the change's own).
function defaultRefs(root) {
  const originHead = tryGit(root, ['symbolic-ref', 'refs/remotes/origin/HEAD']);
  return [originHead, 'refs/heads/main', 'refs/heads/master', 'refs/remotes/origin/main', 'refs/remotes/origin/master'].filter(Boolean);
}
const isCommit = (root, ref) => tryGit(root, ['rev-parse', '--verify', '--quiet', `${ref}^{commit}`]);

/** The repository's default branch as a ref that exists (origin's HEAD, else main or master), or null. */
export function defaultBranch(root) {
  return defaultRefs(root).find((ref) => isCommit(root, ref)) || null;
}

function defaultBase(root) {
  const current = tryGit(root, ['symbolic-ref', '--quiet', 'HEAD']);
  // On the default branch itself the base is HEAD: only uncommitted work, as the skill promises.
  return defaultRefs(root).find((ref) => ref.replace(/^refs\/remotes\/origin\//, 'refs/heads/') !== current && isCommit(root, ref)) || 'HEAD';
}

export function resolveBase(root, base) {
  const ref = base || defaultBase(root);
  // A ref starting with "-" would reach git as an option. Refused here rather than passed after
  // --end-of-options, which needs Git 2.24 (the hub supports 2.23).
  if (ref.startsWith('-')) throw new UsageError('--base must not start with "-"');
  if (!tryGit(root, ['rev-parse', '--verify', '--quiet', `${ref}^{commit}`])) throw new UsageError('unknown base: --base (or the default branch) names no commit in this repository');
  const mergeBase = tryGit(root, ['merge-base', ref, 'HEAD']) || tryGit(root, ['rev-parse', ref]);
  return { ref, commit: mergeBase };
}

// The path in a `--- a/<path>` or `+++ b/<path>` header. Git adds a tab after a path that contains
// a space, and quotes a path with special characters ("a/x\"y", with octal escapes for bytes).
function unquote(p) {
  if (p.startsWith('"') && p.endsWith('"')) {
    const bytes = [];
    const body = p.slice(1, -1);
    for (let i = 0; i < body.length; i += 1) {
      if (body[i] !== '\\') { bytes.push(...Buffer.from(body[i])); continue; }
      const octal = /^[0-7]{3}/.exec(body.slice(i + 1));
      if (octal) { bytes.push(parseInt(octal[0], 8)); i += 3; continue; }
      const escaped = body[i + 1];
      bytes.push(...Buffer.from({ n: '\n', t: '\t' }[escaped] ?? escaped));
      i += 1;
    }
    return Buffer.from(bytes).toString('utf8');
  }
  return p;
}

function diffPath(header) {
  const p = header.slice(4).replace(/\t$/, '');
  return p === '/dev/null' ? null : unquote(p).replace(/^[ab]\//, '');
}

// The path in `diff --git a/<path> b/<path>` when both sides name one file, which is all a change
// with no content lines has (an empty or binary file, a mode change). The two halves are the same
// length, so a space inside the path cannot split it wrongly. A rename has its own lines.
function headerPath(line) {
  const rest = line.slice('diff --git '.length);
  const half = (rest.length - 1) / 2;
  if (!Number.isInteger(half) || rest[half] !== ' ') return null;
  const [a, b] = [unquote(rest.slice(0, half)), unquote(rest.slice(half + 1))];
  return a.startsWith('a/') && b.startsWith('b/') && a.slice(2) === b.slice(2) ? a.slice(2) : null;
}

function parseDiff(text) {
  const files = [];
  let file = null;
  let newLine = 0;
  let inHunk = false;
  for (const line of text.split('\n')) {
    if (line.startsWith('diff --git ')) {
      const p = headerPath(line);
      file = { path: p, oldPath: p, deleted: false, added: [], removed: [] };
      files.push(file);
      inHunk = false;
    } else if (!file) {
      continue;
    } else if (!inHunk && line.startsWith('deleted file mode ')) {
      file.deleted = true;
    } else if (!inHunk && line.startsWith('new file mode ')) {
      file.oldPath = null;
    } else if (!inHunk && line.startsWith('rename from ')) {
      file.oldPath = unquote(line.slice('rename from '.length));
    } else if (!inHunk && line.startsWith('rename to ')) {
      file.path = unquote(line.slice('rename to '.length));
    } else if (!inHunk && line.startsWith('--- ')) {
      file.oldPath = diffPath(line);
    } else if (!inHunk && line.startsWith('+++ ')) {
      const p = diffPath(line);
      file.deleted = p === null;
      file.path = p ?? file.oldPath;
    } else if (line.startsWith('@@')) {
      newLine = Number(/\+(\d+)/.exec(line)[1]);
      inHunk = true;
    } else if (inHunk && line.startsWith('+')) {
      file.added.push({ n: newLine++, text: line.slice(1) });
    } else if (inHunk && line.startsWith('-')) {
      file.removed.push(line.slice(1));
    }
  }
  return files.filter((f) => f.path);
}

// One untracked file as an all-added change, or null when it cannot or should not be read.
export function readUntracked(root, rel) {
  try {
    const abs = path.join(root, rel);
    // lstat: a link is not followed, since what it points to may be a file that is kept out, or outside the repository.
    const stat = fs.lstatSync(abs, { throwIfNoEntry: false });
    if (!stat || !stat.isFile() || stat.size > MAX_UNTRACKED_BYTES) return null;
    const text = fs.readFileSync(abs, 'utf8');
    if (text.includes('\0')) return null;
    const added = text.split('\n').map((t, i) => ({ n: i + 1, text: t }));
    if (added.length && added[added.length - 1].text === '') added.pop();
    return { path: rel, oldPath: null, deleted: false, added, removed: [] };
  } catch {
    return null;
  }
}

// A file the checks leave out (a generated or vendored folder, a lockfile) is named, not read: an
// untracked node_modules that is not ignored would otherwise be read whole and then dropped.
function untrackedFiles(root) {
  const rels = git(root, ['ls-files', '--others', '--exclude-standard', '-z']).split('\0').filter(Boolean);
  const nameOnly = (rel) => ({ path: rel, oldPath: null, deleted: false, added: [], removed: [] });
  const files = rels.map((rel) => (SKIP_PATH.test(rel) ? nameOnly(rel) : readUntracked(root, rel))).filter(Boolean);
  return { files, skipped: rels.length - files.length };
}

// File names only, for the gate (no diff content is read). `all` keeps every name, so a generated
// file can still trigger a gate (a regenerated OpenAPI spec); `files`, which the language gates
// receive, leaves generated and vendored files out.
const names = (root, args) => git(root, [...args, '-z']).split('\0').filter(Boolean);
const fileSets = (root, all, extra = {}) => ({ root, all, files: all.filter((p) => !GENERATED_PATH.test(p)), ...extra });

/** Files changed since the base, plus untracked files: the change, with edits not committed yet. */
export function changedNames(repoArg, baseArg) {
  const root = repoRoot(repoArg);
  const base = resolveBase(root, baseArg);
  const changed = names(root, ['diff', '--name-only', '--diff-filter=ACMR', base.commit]);
  const deleted = names(root, ['diff', '--name-only', '--diff-filter=D', base.commit]);
  const untracked = names(root, ['ls-files', '--others', '--exclude-standard']);
  return fileSets(root, [...new Set([...changed, ...untracked])], { deleted: deleted.filter((p) => !GENERATED_PATH.test(p)) });
}

/**
 * Staged files. In a merge, only the files the merge itself changed: a file taken as it is from
 * the other side differs from HEAD but not from MERGE_HEAD, and was checked on its own branch.
 * `partly` lists staged files that also have unstaged edits (submodule pointers left out);
 * `unstaged` the tracked files outside the commit with unstaged edits, `untracked` how many files
 * git does not know, and `deleted` the files the commit removes.
 */
export function stagedNames(repoArg) {
  const root = repoRoot(repoArg);
  const mergeHead = tryGit(root, ['rev-parse', '--verify', '--quiet', 'MERGE_HEAD']);
  const fromMerge = mergeHead ? new Set(names(root, ['diff', '--cached', '--name-only', mergeHead])) : null;
  const inCommit = (list) => (fromMerge ? list.filter((f) => fromMerge.has(f)) : list);
  const all = inCommit(names(root, ['diff', '--cached', '--name-only', '--diff-filter=ACMR']));
  const deleted = inCommit(names(root, ['diff', '--cached', '--name-only', '--diff-filter=D'])).filter((p) => !GENERATED_PATH.test(p));
  const unstaged = names(root, ['diff', '--name-only', '--ignore-submodules=all']);
  const unstagedSet = new Set(unstaged);
  const inCommitSet = new Set(all);
  const untracked = names(root, ['ls-files', '--others', '--exclude-standard']).filter((p) => !GENERATED_PATH.test(p));
  return fileSets(root, all, {
    deleted,
    partly: all.filter((f) => unstagedSet.has(f)),
    unstaged: unstaged.filter((f) => !inCommitSet.has(f) && !GENERATED_PATH.test(f)),
    untracked: untracked.length,
  });
}

/** Every tracked file. */
export function trackedNames(repoArg) {
  const root = repoRoot(repoArg);
  return fileSets(root, names(root, ['ls-files']));
}

export function changeSet(repoArg, baseArg) {
  const root = repoRoot(repoArg);
  const base = resolveBase(root, baseArg);
  const tracked = parseDiff(git(root, ['diff', '--no-color', '--no-ext-diff', '-U0', '-M', base.commit]));
  const untracked = untrackedFiles(root);
  const all = [...tracked, ...untracked.files];
  const changes = all.filter((c) => !SKIP_PATH.test(c.path));
  const skippedGenerated = all.filter((c) => GENERATED_PATH.test(c.path)).length;
  return { root, base, changes, changedPaths: new Set(all.map((c) => c.path)), skippedUntracked: untracked.skipped, skippedGenerated };
}
