#!/usr/bin/env node
// breakage.mjs: breaks the script on purpose, one small change at a time, and checks that the
// tests notice. A change the tests do not notice ("survivor") marks code no test protects.
// Not part of run.sh: each change needs a full test run. Needs Node.js 18+, bash and git.
//
// Usage: node packs/code-quality/tests/breakage.mjs [--per-module N] [--workers N] [--floor PCT]
//   --per-module  changes tried in each module (default 8), spread evenly over its lines
//   --workers     test runs in parallel (default 4), each in its own copy of the repository
//   --floor       exit 1 when fewer than this share of the changes are noticed (default 80)
// Exit: 0 at or above the floor · 1 below it · 2 the tests fail before any change is made.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const HUB = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const SCRIPTS = 'packs/code-quality/skills/code-quality-check/scripts';
const TESTS = 'packs/code-quality/tests/run.sh';
const RUN_TIMEOUT_MS = 300_000;
const NOT_COPIED = ['.git', 'node_modules', '.reviews', '.ruff_cache'];

// The small changes (data): each turns one piece of logic into its opposite or into nothing.
const CHANGES = [
  { name: '=== to !==', re: / === /, to: ' !== ' },
  { name: '!== to ===', re: / !== /, to: ' === ' },
  { name: '&& to ||', re: / && /, to: ' || ' },
  { name: '|| to &&', re: / \|\| /, to: ' && ' },
  { name: 'drop a "not"', re: /\(!(?=[\w(])/, to: '(' },
  { name: '< to >=', re: / < /, to: ' >= ' },
  { name: '> to <=', re: / > /, to: ' <= ' },
  { name: 'test() is always true', re: /\b[\w.]+\.test\(([^()]|\([^()]*\))*\)/, to: 'true' },
  { name: 'includes() is always true', re: /\b[\w.]+\.includes\(([^()]|\([^()]*\))*\)/, to: 'true' },
  { name: 'return nothing', re: /^(\s*)return (?!\[\]|null|''|;).+;$/, to: '$1return undefined;' },
  { name: 'empty list', re: /= \[(?=['/{])[^\]]+\];$/, to: '= [];' },
];

function option(name, fallback) {
  const at = process.argv.indexOf(`--${name}`);
  return at > 0 ? Number(process.argv[at + 1]) : fallback;
}

// Every place a change applies in one module: { file, line, change }. Comment lines are skipped.
function sitesOf(file) {
  const lines = fs.readFileSync(path.join(HUB, file), 'utf8').split('\n');
  const sites = [];
  lines.forEach((text, i) => {
    if (/^\s*(\/\/|\*|\/\*)/.test(text)) return;
    CHANGES.forEach((change) => { if (change.re.test(text)) sites.push({ file, line: i + 1, change }); });
  });
  return sites;
}

// n sites spread evenly over the list, so every part of a module is tried.
const spread = (sites, n) => (sites.length <= n ? sites : Array.from({ length: n }, (_, k) => sites[Math.floor((k * sites.length) / n)]));

function copyRepo() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'cq-breakage-'));
  fs.cpSync(HUB, dir, { recursive: true, filter: (src) => !NOT_COPIED.includes(path.basename(src)) });
  return dir;
}

const runTests = (dir) => new Promise((resolve) => {
  const child = spawn('bash', [TESTS], { cwd: dir, stdio: 'ignore' });
  const timer = setTimeout(() => child.kill('SIGKILL'), RUN_TIMEOUT_MS);
  child.on('exit', (code) => { clearTimeout(timer); resolve(code === 0); });
});

// One change in one copy: 'noticed', 'survived', or 'skipped' when the changed file no longer parses.
async function tryChange(dir, site) {
  const target = path.join(dir, site.file);
  const original = fs.readFileSync(target, 'utf8');
  const lines = original.split('\n');
  lines[site.line - 1] = lines[site.line - 1].replace(site.change.re, site.change.to);
  fs.writeFileSync(target, lines.join('\n'));
  try {
    if (spawnSync('node', ['--check', target]).status !== 0) return 'skipped';
    return (await runTests(dir)) ? 'survived' : 'noticed';
  } finally {
    fs.writeFileSync(target, original);
  }
}

async function worker(queue, results) {
  const dir = copyRepo();
  try {
    for (let site = queue.shift(); site; site = queue.shift()) {
      const outcome = await tryChange(dir, site);
      results.push({ ...site, outcome });
      console.log(`${outcome.padEnd(8)} ${site.file.replace(`${SCRIPTS}/`, '')}:${site.line}  ${site.change.name}`);
    }
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

async function main() {
  const perModule = option('per-module', 8);
  const floor = option('floor', 80);
  const modules = ['check.mjs', ...fs.readdirSync(path.join(HUB, SCRIPTS, 'lib')).filter((f) => f.endsWith('.mjs')).sort().map((f) => `lib/${f}`)];
  const queue = modules.flatMap((m) => spread(sitesOf(`${SCRIPTS}/${m}`), perModule));
  const baseline = copyRepo();
  const sound = await runTests(baseline);
  fs.rmSync(baseline, { recursive: true, force: true });
  if (!sound) { console.error('breakage: the tests fail before any change is made; fix that first'); return 2; }
  console.log(`breakage: ${queue.length} changes in ${modules.length} modules`);
  const results = [];
  await Promise.all(Array.from({ length: option('workers', 4) }, () => worker(queue, results)));
  const counted = results.filter((r) => r.outcome !== 'skipped');
  const noticed = counted.filter((r) => r.outcome === 'noticed').length;
  const share = counted.length ? Math.round((noticed * 100) / counted.length) : 0;
  console.log(`\nbreakage: ${noticed} of ${counted.length} changes noticed (${share}%); floor ${floor}%`);
  return share >= floor ? 0 : 1;
}

process.exitCode = await main();
