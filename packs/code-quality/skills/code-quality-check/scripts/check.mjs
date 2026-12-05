#!/usr/bin/env node
// check.mjs: the deterministic half of code-quality-check. Needs only Node.js 16.7+ and git.
//
// Features:  scan    did this change lower the bar, as far as the script can know exactly? (a
//                    focused test, a deleted test file); the rest is named as not checked
//            deps    did a manifest's dependencies change without its lockfile?
//            standards  parse and validate the standards block of code-quality-rules.md
//            gate    run the repo's gate commands: --hook (after an agent edit), --quick (after
//                    each step), --staged (pre-commit), --changed (CI) or --all (debt report)
//            (none)  scan + deps
// Patterns:  files are known by name (lib/common.mjs, lib/deps.mjs, lib/scan.mjs), so a new
//            language or tool is a new name in a list. Findings share one line format.
// Exit:      0 no blocking finding · 1 blocking findings · 2 usage or environment error.
//
// Usage: node check.mjs [scan|deps] [--repo DIR] [--base REF] [--all]
//        node check.mjs standards [--repo DIR] [--json]
//        node check.mjs gate --hook|--quick|--staged|--changed|--all [--base REF] [--repo DIR] [--trust-rules]

import fs from 'node:fs';
import { MAX_PER_RULE, UsageError } from './lib/common.mjs';
import { changeSet } from './lib/changes.mjs';
import { SCAN_RULES, scan } from './lib/scan.mjs';
import { noteMigrations } from './lib/db.mjs';
import { deps } from './lib/deps.mjs';
import { render } from './lib/report.mjs';
import { readStandards, shareableStandards } from './lib/standards.mjs';
import { limitSettingErrors, noteMapErrors, standardsNotice } from './lib/standards-sync.mjs';
import { GATE_MODES, hookGate, runMode } from './lib/gate.mjs';

const COMMANDS = ['all', 'scan', 'deps', 'standards', 'gate'];
const MODES = Object.keys(GATE_MODES);
const FLAGS = ['--all', '--json', '--trust-rules', ...MODES.map((m) => `--${m}`)];

function parseArgs(argv) {
  const opts = { command: 'all', repo: process.cwd(), base: null, all: false, json: false };
  const args = [...argv];
  if (args[0] && !args[0].startsWith('-')) opts.command = args.shift();
  if (!COMMANDS.includes(opts.command)) throw new UsageError('unknown command (see --help)');
  while (args.length) {
    const a = args.shift();
    if (a === '--repo' || a === '--base') {
      if (!args.length) throw new UsageError(`${a} needs a value`);
      opts[a.slice(2)] = args.shift();
    } else if (FLAGS.includes(a)) {
      opts[a.slice(2)] = true;
    } else if (a === '-h' || a === '--help') {
      opts.command = 'help';
    } else {
      throw new UsageError('unknown option (see --help)');
    }
  }
  return opts;
}

function runChecks(opts) {
  const set = changeSet(opts.repo, opts.base);
  const { base, changes } = set;
  const scope = { notChecked: new Set(['design, logic and edge cases (run the full review)']), ran: new Set() };
  const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
  if (set.skippedUntracked) scope.notChecked.add(`${plural(set.skippedUntracked, 'untracked file')} skipped (unreadable, too large or binary)`);
  if (set.skippedGenerated) scope.notChecked.add(`${plural(set.skippedGenerated, 'changed file')} in build, vendor, dist or generated folders skipped`);
  const findings = [];
  if (opts.command !== 'deps') {
    findings.push(...scan(changes, scope));
    noteMigrations(changes, scope);
    SCAN_RULES.forEach((rule) => scope.ran.add(rule));
  }
  if (opts.command !== 'scan') findings.push(...deps(set, scope));
  const label = opts.command === 'all' ? 'scan + deps' : opts.command;
  const header = `code-quality-check (${label}) · base ${base.commit.slice(0, 7)} · ${changes.length} files changed`;
  const maxPerRule = opts.all ? Infinity : undefined;
  console.log(render(findings, { header, notChecked: [...scope.notChecked], ran: [...scope.ran], maxPerRule }));
  const notice = standardsNotice(set.root);
  if (notice) console.log(notice);
  return findings.some((f) => f.severity === 'red') ? 1 : 0;
}

// hook: exit 2 means "problems shown to the agent" (Claude Code's PostToolUse convention).
function runGate(opts) {
  const modes = MODES.filter((m) => opts[m]);
  if (modes.length !== 1) throw new UsageError(`gate needs exactly one of ${MODES.map((m) => `--${m}`).join(', ')}`);
  const [mode] = modes;
  if (mode === 'hook') {
    const { code, stderr } = hookGate(opts.repo, fs.readFileSync(0, 'utf8'));
    if (stderr) process.stderr.write(`${stderr}\n`);
    return code;
  }
  if (GATE_MODES[mode].needsBase && !opts.base) throw new UsageError(`gate --${mode} needs --base REF (the branch the change targets)`);
  const { code, text } = runMode(mode, opts.repo, opts.base, { trustRules: Boolean(opts['trust-rules']) });
  console.log(text);
  return code;
}

// Exit 0 valid, 1 invalid (each problem listed), 2 no rules file or no block (UsageError).
function runStandards(opts) {
  const { standards, errors } = readStandards(opts.repo);
  if (!errors.length) errors.push(...noteMapErrors(opts.repo, standards.file_map), ...limitSettingErrors(opts.repo, standards.limits));
  if (errors.length) {
    console.log(['standards: invalid', ...errors.map((e) => `  - ${e}`)].join('\n'));
    return 1;
  }
  // Gate commands may carry credentials (DATABASE_URL=…), and this output may be shared: each
  // gate is listed by its key, its command is not printed.
  console.log(opts.json ? JSON.stringify(shareableStandards(standards), null, 2) : `standards: valid (${standards.standards_version})`);
  return 0;
}

function main(argv) {
  const opts = parseArgs(argv);
  if (opts.command === 'help') {
    console.log([
      'Usage: node check.mjs [scan|deps] [--repo DIR] [--base REF] [--all]',
      '       node check.mjs standards [--repo DIR] [--json]',
      `       node check.mjs gate ${MODES.map((m) => `--${m}`).join('|')} [--base REF] [--repo DIR] [--trust-rules]`,
      '--trust-rules runs the gates although the change edits the standards block (the commands they run): read that edit first.',
      `--all lists every finding; by default each rule shows at most ${MAX_PER_RULE}.`,
    ].join('\n'));
    return 0;
  }
  if (opts.command === 'standards') return runStandards(opts);
  if (opts.command === 'gate') return runGate(opts);
  return runChecks(opts);
}

// Exit 1 means "blocking findings", so any failure, expected or not, must be 2 ("could not run"),
// reported as one plain line: the caller is often an agent reading the exit code. The line is
// fixed words: a usage message of this script (which echoes no value it was given), or the kind
// of error. A tool's own error text is never passed on; CODE_QUALITY_DEBUG=1 prints it for the
// person at the keyboard.
const ERROR_CODE = /^[A-Z][A-Z0-9_]{1,40}$/;
function failureLine(err) {
  if (err instanceof UsageError) return err.message;
  if (process.env.CODE_QUALITY_DEBUG) console.error(err);
  const code = ERROR_CODE.test(`${err.code}`) ? err.code : Number.isInteger(err.status) ? `exit ${err.status}` : 'no code';
  return `unexpected error (${code}); set CODE_QUALITY_DEBUG=1 to see it`;
}

try {
  process.exitCode = main(process.argv.slice(2));
} catch (err) {
  console.error(`check.mjs: ${failureLine(err)}`);
  process.exitCode = 2;
}
