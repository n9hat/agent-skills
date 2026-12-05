#!/usr/bin/env node
// Install skill packs into a project.
// Usage: node install.js [options] PACK...  |  node install.js --all  |  node install.js --list
//   PACK             name of a pack in packs/ or in a --packs-dir
//   --all            install every pack found
//   --list           list the packs found, then exit
//   --packs-dir DIR  also look for packs in DIR (repeatable), e.g. a private repo
//   --target DIR     project to install into (default: current directory)
//   --no-hook        skip startup hooks (passed on to each pack's own installer)
// Same behaviour as install.sh, for machines without bash (needs Node 16.7+).
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const HUB = __dirname;
const SKILL_DIRS = [path.join('.agents', 'skills'), path.join('.claude', 'skills')];

function fail(message, code) {
  console.error(message);
  process.exit(code);
}

function isDir(p) {
  return fs.existsSync(p) && fs.statSync(p).isDirectory();
}

function parseArgs(argv) {
  const opts = { packDirs: [path.join(HUB, 'packs')], target: process.cwd(), all: false, list: false, packs: [], pass: [] };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--packs-dir') {
      if (!argv[i + 1] || !isDir(argv[i + 1])) fail('--packs-dir needs an existing directory', 2);
      opts.packDirs.push(path.resolve(argv[++i]));
    } else if (arg === '--target') {
      if (!argv[i + 1]) fail('--target needs a directory', 2);
      opts.target = argv[++i];
    } else if (arg === '--no-hook') {
      opts.pass.push('--no-hook');
    } else if (arg === '--all') {
      opts.all = true;
    } else if (arg === '--list') {
      opts.list = true;
    } else if (arg === '-h' || arg === '--help') {
      console.log('Usage: node install.js [--packs-dir DIR] [--target DIR] [--no-hook] PACK... | --all | --list');
      process.exit(0);
    } else if (arg.startsWith('-')) {
      fail(`Unknown option: ${arg} (see --help)`, 2);
    } else {
      opts.packs.push(arg);
    }
  }
  return opts;
}

// Map of pack name to directory; the first directory wins on a name clash.
function findPacks(packDirs) {
  const packs = new Map();
  for (const dir of packDirs) {
    for (const name of fs.readdirSync(dir).sort()) {
      const pack = path.join(dir, name);
      if (!packs.has(name) && isDir(path.join(pack, 'skills'))) packs.set(name, pack);
    }
  }
  return packs;
}

function skillsOf(pack) {
  const skillsDir = path.join(pack, 'skills');
  return fs.readdirSync(skillsDir).sort().filter((skill) => fs.existsSync(path.join(skillsDir, skill, 'SKILL.md')));
}

function isLink(p) {
  try { return fs.lstatSync(p).isSymbolicLink(); } catch { return false; }
}

// Every file under dir, as paths relative to it; symbolic links are listed, never followed.
function filesUnder(dir, rel = '') {
  if (!fs.existsSync(path.join(dir, rel))) return [];
  return fs.readdirSync(path.join(dir, rel), { withFileTypes: true }).flatMap((entry) => {
    const child = path.join(rel, entry.name);
    return entry.isDirectory() ? filesUnder(dir, child) : [child];
  });
}

// The target may be someone else's clone. A symbolic link where the installer writes would send
// the write outside the project, so every such link is found before anything is written.
function linksInTheWay(target, packDirs) {
  const links = [];
  for (const dir of SKILL_DIRS) {
    const parts = dir.split(path.sep);
    for (let i = 1; i <= parts.length; i++) {
      const p = path.join(...parts.slice(0, i));
      if (isLink(path.join(target, p))) links.push(p);
    }
    for (const pack of packDirs) {
      for (const skill of skillsOf(pack)) {
        const dest = path.join(dir, skill);
        if (isLink(path.join(target, dest))) { links.push(dest); continue; }
        for (const file of filesUnder(path.join(target, dest))) {
          if (isLink(path.join(target, dest, file))) links.push(path.join(dest, file));
        }
      }
    }
  }
  return [...new Set(links)];
}

// A file name from the target goes into the installer's output: every byte outside printable
// ASCII is shown as "?", so a name cannot put an escape code or a line break there.
const shown = (name) => Buffer.from(name).toString('latin1').replace(/[^\x20-\x7e]/g, '?');
const byBytes = (a, b) => Buffer.compare(Buffer.from(a), Buffer.from(b));

// What a re-install is about to replace, and what it finds that the pack does not ship. A file
// differs after a local edit and also after a pack upgrade; the installer cannot tell which.
function replacedNote(source, destination) {
  const shipped = new Set(filesUnder(source));
  const there = filesUnder(destination).sort(byBytes);
  const changed = there.filter((f) => shipped.has(f) && !fs.readFileSync(path.join(source, f)).equals(fs.readFileSync(path.join(destination, f))));
  const extra = there.filter((f) => !shipped.has(f));
  if (changed.length === 0 && extra.length === 0) return '';
  const parts = [];
  if (changed.length) parts.push(`replaced ${changed.length} file${changed.length === 1 ? '' : 's'} that differed from the pack (local edits, if any, are gone; see git diff)`);
  if (extra.length) parts.push(`not in the pack, left in place: ${extra.map(shown).join(', ')}`);
  return parts.join('; ');
}

function installPack(name, pack, target, pass) {
  const hasJs = fs.existsSync(path.join(pack, 'install.js'));
  if (!hasJs && fs.existsSync(path.join(pack, 'install.sh'))) {
    fail(`Pack ${name} has only a bash installer; run install.sh instead.`, 1);
  }
  const skillsDir = path.join(pack, 'skills');
  for (const skill of skillsOf(pack)) {
    for (const dir of SKILL_DIRS) {
      const dest = path.join(dir, skill);
      const note = replacedNote(path.join(skillsDir, skill), path.join(target, dest));
      fs.cpSync(path.join(skillsDir, skill), path.join(target, dest), { recursive: true });
      console.log(`Installed ${dest}`);
      if (note) console.log(`${dest}: ${note}`);
    }
  }
  if (hasJs) {
    try {
      execFileSync(process.execPath, [path.join(pack, 'install.js'), '--target', target, ...pass], { stdio: 'inherit' });
    } catch (err) {
      process.exit(err.status || 1);
    }
  }
}

const opts = parseArgs(process.argv.slice(2));
const packs = findPacks(opts.packDirs);

if (opts.list) {
  for (const [name, pack] of packs) console.log(`${name}\t${pack}`);
  process.exit(0);
}

const names = opts.all ? [...packs.keys()] : opts.packs;
if (names.length === 0) fail('Name at least one pack, or use --all (see --list)', 2);
for (const name of names) {
  if (!packs.has(name)) fail(`Unknown pack: ${name} (see --list)`, 2);
}
if (!isDir(opts.target)) fail(`Target is not a directory: ${opts.target}`, 2);
const target = path.resolve(opts.target);
const links = linksInTheWay(target, names.map((name) => packs.get(name)));
if (links.length > 0) {
  fail(`Refusing to install: these are symbolic links, and writing through them could change files outside the project:\n  ${links.map(shown).join('\n  ')}\nReplace them with real files or folders and run again. Nothing was written.`, 1);
}

for (const name of names) installPack(name, packs.get(name), target, opts.pass);
console.log('Done. Commit the new files so everyone who clones the project gets these skills.');
