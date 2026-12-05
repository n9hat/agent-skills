// report.mjs: renders findings in one line format, most severe first, capped per rule,
// with a fix line and the NOT CHECKED scope.

import { MAX_PER_RULE, SEVERITY } from './common.mjs';

const FIX = {
  'BAR-FOCUS-TEST': 'Remove .only, fdescribe or fit: it silently stops every other test in the file from running.',
  'BAR-TEST-DELETED': 'Restore the test, or point to the test that now covers the same behaviour.',
  'DEP-LOCKFILE-STALE': 'Re-run the package manager install so the lockfile matches the manifest, and commit both.',
};

function formatFinding(f) {
  const s = SEVERITY[f.severity];
  return `${s.icon} ${s.word} · ${f.rule} · ${f.loc} — ${f.title}`;
}

// view: { header, notChecked, ran, maxPerRule }. maxPerRule caps the lines per rule to keep
// output short (Infinity for the full list); ran lists the rule IDs that were checked.
export function render(findings, { header, notChecked, ran = [], maxPerRule = MAX_PER_RULE }) {
  const sorted = [...findings].sort((a, b) => SEVERITY[a.severity].rank - SEVERITY[b.severity].rank);
  const lines = [header, ''];
  const perRule = {};
  for (const f of sorted) {
    perRule[f.rule] = (perRule[f.rule] || 0) + 1;
    if (perRule[f.rule] > maxPerRule) continue;
    lines.push(formatFinding(f), `   fix: ${FIX[f.rule] || 'See the rule.'}`);
  }
  for (const [rule, n] of Object.entries(perRule)) {
    if (n > maxPerRule) lines.push(`… and ${n - maxPerRule} more ${rule} findings (--all lists them)`);
  }
  const count = (sev) => findings.filter((f) => f.severity === sev).length;
  lines.push('', `${findings.length} finding${findings.length === 1 ? '' : 's'} · 🔴 ${count('red')} · 🟠 ${count('amber')} · 🟡 ${count('yellow')}`);
  const clean = ran.filter((rule) => !perRule[rule]);
  if (clean.length) lines.push(`NO FINDINGS: ${clean.join(', ')}`);
  lines.push(`NOT CHECKED: ${notChecked.join('; ')}`);
  return lines.join('\n');
}
