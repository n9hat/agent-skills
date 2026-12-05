// tool-output.mjs: the files a lint, type or migration tool's output mentions.
// A tool's output is never passed on (it quotes source lines), and no tool's layout is read. Each
// word of the output is looked up on disk instead: a word that is the path of a file in the
// repository is a place, with the line and column when digits follow the path directly
// ("path:3:1", "path(3,1)"). What is shown is the file's own path and those numbers, nothing else:
// no message and no rule name. A path with a space in it is not found, and a relative path that
// fits two files of the repository names neither; such a line is only counted.

import fs from 'node:fs';
import path from 'node:path';
import { hasControl } from './common.mjs';
import { tryGit } from './changes.mjs';

// Colour codes, terminal links and carriage returns are not part of a path: tools print them on a
// terminal or when FORCE_COLOR is set.
const ESCAPES = /\u001b\][^\u0007\u001b]*(?:\u0007|\u001b\\)|\u001b\[[0-9;?]*[ -/]*[@-~]/g;
export const plainText = (text) => text.replace(ESCAPES, '').replace(/\r/g, '');
export const outputLines = (out) => out.split('\n').filter((l) => l.trim());

export const outside = (rel) => rel === '..' || rel.startsWith(`..${path.sep}`) || path.isAbsolute(rel);
export const realPath = (p) => { try { return fs.realpathSync(p); } catch { return path.resolve(p); } };
// A line longer than this names no place (and is not split into words).
const MAX_LINE = 2000;
// A word as a tool may print a place: the path, then ":line[:col]" or "(line,col)", then punctuation.
const PLACE = /^(?<file>.+?)(?::(?<line>\d+)(?::(?<col>\d+))?|\((?<row>\d+),(?<column>\d+)\))?[:,.;)\]>'"]*$/;
const WRAPPED = /^[[(<'"]+/;

// The repository's own path of a file, or null when `printed` names no file inside it. `printed`
// may be relative or absolute (under the repository's real path or the path it was given by). What
// is returned is the file's real path inside the repository, never the printed text.
function repoFile(roots, printed) {
  const [real] = roots;
  if (!printed || hasControl(printed)) return null;
  const rel = path.isAbsolute(printed) ? roots.map((base) => path.relative(base, printed)).find((r) => !outside(r)) : printed;
  if (!rel) return null;
  try {
    const abs = fs.realpathSync(path.resolve(real, rel));
    const inside = path.relative(real, abs);
    // The real path is what gets printed, so it is checked too: a plainly named link may lead to
    // a file whose own name holds control characters.
    return !outside(inside) && !hasControl(inside) && fs.statSync(abs).isFile() ? inside.split(path.sep).join('/') : null;
  } catch { return null; }
}

// The place a word names: the word itself as a file, else its path part with the numbers after it.
function placeOf(roots, word) {
  for (const w of [word, word.replace(WRAPPED, '')]) {
    const whole = repoFile(roots, w);
    if (whole) return { file: whole };
    const g = PLACE.exec(w)?.groups;
    const file = g && repoFile(roots, g.file);
    if (file) return { file, line: g.line || g.row, col: g.col || g.column };
  }
  return null;
}

/**
 * The places a tool's output names: [{ file, line, col }] (line and col may be missing), at most
 * one per line of output. Every other line is left for the caller to count.
 */
export function namedPlaces(repo, out) {
  const roots = [realPath(repo), path.resolve(repo)];
  const elsewhere = sameNameElsewhere(roots[0]);
  const places = [];
  for (const line of outputLines(out)) {
    if (line.length > MAX_LINE) continue;
    for (const word of line.split(/\s+/).filter(Boolean)) {
      const place = placeOf(roots, word);
      if (!place) continue;
      // A tool run from a subfolder prints paths from there: "src/a.ts" may be the root's file
      // or frontend/src/a.ts. When both exist the word names neither, and the line is only counted.
      if (path.isAbsolute(word.replace(WRAPPED, '')) || !elsewhere(place.file)) places.push(place);
      break;
    }
  }
  return places;
}

// Whether another file of the repository ends with the same path (asked per file, listed once).
function sameNameElsewhere(root) {
  let files = null;
  return (file) => {
    files ??= (tryGit(root, ['ls-files', '-z', '--cached', '--others', '--exclude-standard']) || '').split('\0');
    return files.some((f) => f !== file && f.endsWith(`/${file}`));
  };
}

/** A place as it is shown: "path[:line[:col]]". */
export const placeText = (p) => `${p.file}${p.line ? `:${p.line}` : ''}${p.line && p.col ? `:${p.col}` : ''}`;
