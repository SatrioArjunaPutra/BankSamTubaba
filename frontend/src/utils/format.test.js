import test from 'node:test';
import assert from 'node:assert/strict';
import { formatDurasiJam, inisial } from './format.js';

test('inisial memakai huruf awal dua kata pertama', () => {
  assert.equal(inisial('Bentor Demo 1A'), 'BD');
  assert.equal(inisial('siti'), 'S');
  assert.equal(inisial('  '), '?');
  assert.equal(inisial(null), '?');
});

test('durasi jam desimal dibaca sebagai jam dan menit', () => {
  assert.equal(formatDurasiJam(7.76), '7 jam 46 mnt');
  assert.equal(formatDurasiJam(5), '5 jam');
  assert.equal(formatDurasiJam(0.75), '45 mnt');
  assert.equal(formatDurasiJam(null), '-');
});
