// scan.mjs: did this change lower the bar? The script states two plain facts about the change: a
// test file was deleted, and a test is focused (.only, fdescribe, fit), which stops every other test
// in its file. Everything else that lowers the bar (a new suppression, a skipped test, removed
// assertions, a loosened tool setting, a lowered threshold, a swallowed error) needs a reader that
// can tell added from moved and conditional from unconditional: it is named under NOT CHECKED for
// the full review, and changed settings files are named for a person to read.

import { finding, isTest, isTestFile, printable } from './common.mjs';

// .only on a test or suite, with other modifiers before or after it (it.concurrent.only,
// test.only.each), called or used as a tagged template, and Jasmine's fdescribe( and fit(. A
// fit is judged only as a plain call whose first argument is a test name in quotes: model.fit()
// and fit(rows, 2) are ordinary code. Only JavaScript and TypeScript have these.
const FOCUSES = [/\b(it|test|describe|context|suite)(\.\w+)*\.only(\.\w+)*\s*[(\x60]/, /\bfdescribe\s*\(/, /(?<![.\w$])fit\s*\(\s*['"\x60]/];
const FOCUS_FILE = /\.[cm]?[jt]sx?$/;
const SETTINGS_PATH = /(^|\/)(tsconfig[\w.-]*\.json|jsconfig\.json|\.eslintrc[\w.]*|eslint\.config\.[cm]?[jt]s|biome\.jsonc?|pyproject\.toml|setup\.cfg|tox\.ini|\.flake8|mypy\.ini|\.pylintrc|\.?ruff\.toml|\.golangci\.ya?ml|\.rubocop\.yml|phpstan\.neon(\.dist)?|psalm\.xml|(jest|vitest)\.config\.[\w.]+|\.nycrc(\.json|\.ya?ml)?|\.c8rc(\.json)?|\.coveragerc|\.?codecov\.ya?ml|[\w.-]+\.csproj|Directory\.Build\.props)$/;
const SETTINGS_NAMED = 3;
const LEFT_TO_REVIEW = 'new suppressions, skipped tests, removed assertions, loosened tool settings, lowered coverage thresholds and swallowed errors (run the full review)';

function focusedTests(changes) {
  const out = [];
  for (const c of changes.filter((ch) => !ch.deleted && isTest(ch.path) && FOCUS_FILE.test(ch.path))) {
    for (const { n, text } of c.added) {
      if (FOCUSES.some((re) => re.test(text))) out.push(finding('red', 'BAR-FOCUS-TEST', `${c.path}:${n}`, 'Test focused'));
    }
  }
  return out;
}

function deletedTests(changes) {
  return changes.filter((ch) => ch.deleted && isTestFile(ch.path)).map((c) => finding('red', 'BAR-TEST-DELETED', c.path, 'Test file deleted'));
}

function settingsNote(changes) {
  const settings = changes.filter((ch) => !ch.deleted && SETTINGS_PATH.test(ch.path));
  if (!settings.length) return null;
  const named = settings.slice(0, SETTINGS_NAMED).map((c) => printable(c.path)).join(', ');
  const more = settings.length > SETTINGS_NAMED ? ` and ${settings.length - SETTINGS_NAMED} more` : '';
  return `tool settings (${named}${more}): read the change`;
}

// Every rule scan() checks, so the report can list the ones that found nothing.
export const SCAN_RULES = ['BAR-FOCUS-TEST', 'BAR-TEST-DELETED'];

// scope: { notChecked: Set of what could not be checked } (see deps.mjs).
export function scan(changes, scope) {
  scope.notChecked.add(LEFT_TO_REVIEW);
  const note = settingsNote(changes);
  if (note) scope.notChecked.add(note);
  return [...focusedTests(changes), ...deletedTests(changes)];
}
