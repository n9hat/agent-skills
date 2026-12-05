// common.mjs: severities, the finding record, and the path and file helpers shared by every check.

import fs from 'node:fs';
import path from 'node:path';

export const SEVERITY = {
  red: { icon: '🔴', word: 'BLOCKING', rank: 0 },
  amber: { icon: '🟠', word: 'SHOULD FIX', rank: 1 },
  yellow: { icon: '🟡', word: 'CONSIDER', rank: 2 },
};
export const MAX_PER_RULE = 10;
// Not scanned: generated or vendored folders (reported as skipped) and lockfiles (checked by deps).
export const GENERATED_PATH = /(^|\/)(node_modules|vendor|dist|build|\.git|generated|__snapshots__)\/|\.min\.[jc]ss?$/;
const LOCKFILE_PATH = /(^|\/)(package-lock\.json|npm-shrinkwrap\.json|yarn\.lock|pnpm-lock\.yaml|bun\.lockb?|uv\.lock|poetry\.lock|pdm\.lock|Pipfile\.lock|go\.sum|Cargo\.lock|Gemfile\.lock|composer\.lock)$/;
export const SKIP_PATH = { test: (p) => GENERATED_PATH.test(p) || LOCKFILE_PATH.test(p) };
// A test file by its name; any file in a test folder (fixtures, helpers and data included).
const TEST_NAME = /\.(test|spec)\.[cm]?[jt]sx?$|(^|\/)test_[^/]+\.py$|_test\.(py|go)$|(Test|Tests|IT)\.(java|kt|cs)$|_spec\.rb$|Test\.php$/;
const TEST_DIR = /(^|\/)(tests?|__tests__|specs?)\//;

export class UsageError extends Error {}

// A file name is printed as it is unless it holds control characters (a line break, an escape
// code), which could pass for a line of output. The C1 range counts (U+009B starts an escape code
// in some terminals), and so do the marks that turn the reading direction round.
const CONTROL = /[\u0000-\u001f\u007f-\u009f\u200e\u200f\u202a-\u202e\u2066-\u2069]/;
const CONTROL_OR_SPACE = new RegExp(`(?:${CONTROL.source}|\\s)+`, 'g');
export const hasControl = (p) => CONTROL.test(p);
export const printable = (p) => (hasControl(p) ? '(a file name with control characters)' : p);

// Every finding goes through here, so no file name can put a line break or an escape code into
// the output: a location with control characters is not shown, and a title loses them.
export function finding(severity, rule, loc, title) {
  return { severity, rule, loc: printable(loc), title: title.replace(CONTROL_OR_SPACE, ' ').trim() };
}

// The repository under check may be someone else's. A file of it is read only when it is a
// regular file of ordinary size: never through a link (which may lead outside the repository, or
// to something endless such as /dev/zero), never a device or a folder, never more than 5 MB.
export const MAX_READ_BYTES = 5 * 1024 * 1024;
/** Why a repository file is not read: 'missing', 'not a regular file', 'too large', or null when it may be. */
export function unreadable(root, rel) {
  let stat;
  try {
    stat = fs.lstatSync(path.join(root, rel), { throwIfNoEntry: false });
    // A folder on the way to the file may be the link: the folder's real place is checked too.
    if (stat && fs.realpathSync(path.dirname(path.join(root, rel))) !== path.join(fs.realpathSync(root), path.dirname(rel))) return 'not a regular file';
  } catch { return 'not a regular file'; }
  if (!stat) return 'missing';
  if (!stat.isFile()) return 'not a regular file';
  return stat.size > MAX_READ_BYTES ? 'too large' : null;
}
/** A repository file as text, or null when unreadable(root, rel) says it is not read. */
export function safeRead(root, rel) {
  if (unreadable(root, rel)) return null;
  try { return fs.readFileSync(path.join(root, rel), 'utf8'); } catch { return null; }
}

export const isTestFile = (p) => TEST_NAME.test(p);
export const isTest = (p) => TEST_NAME.test(p) || TEST_DIR.test(p);
