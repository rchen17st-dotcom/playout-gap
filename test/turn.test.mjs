import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { inspectTrace } from '../_build/js/release/build/inspector/inspector.js';

const executable = fileURLToPath(new URL('../bin/turn.mjs', import.meta.url));
const sample = readFileSync(new URL('../examples/reply.jsonl', import.meta.url), 'utf8');
const lines = sample.trimEnd().split('\n');
const run = input => spawnSync(process.execPath, [executable], { input, encoding: 'utf8' });

test('a complete report contains actual source lines and no extra output', () => {
  const reverse = lines.toReversed().join('\r\n');
  const result = run(reverse);
  assert.equal(result.status, 0);
  assert.equal(result.stderr, '');
  const report = JSON.parse(result.stdout);
  assert.deepEqual(report, JSON.parse(inspectTrace(reverse)));
  assert.equal(report.measurement.tail_ms, 250);
  assert.equal(report.measurement.response_ms, 400);
  assert.deepEqual(report.markers[0], {kind: 'play_stop', line: 1, ms: 1150});
});
test('a retry cannot replace a missing measurement', () => {
  const result = run([...lines.slice(0, 5), lines[1]].join('\n'));
  assert.equal(result.status, 0);
  const { measurement } = JSON.parse(result.stdout);
  assert.deepEqual(measurement.findings, ['missing_play_stop']);
  assert.equal(measurement.duplicates, 1);
  assert.equal('tail_ms' in measurement, false);
});
test('bad data returns no report or input fragments', () => {
  for (const input of [sample + 'PRIVATE', sample + lines[1].replace('"s1"', '"PRIVATE"'),
    sample + lines[1].replace('260', '888'), sample + '{"a":"PRIVATE"}',
    sample + '\n' + lines[2]]) {
    const result = run(input);
    assert.equal(result.status, 2);
    assert.equal(result.stdout, '');
    assert.match(result.stderr, /^Line 7/);
    assert.doesNotMatch(result.stderr, /PRIVATE|s1|888|first_chunk|FAILED|\.mbt|playout_gap/);
  }
});
test('invalid bytes and oversized input stay out of the report', () => {
  for (const input of ['', Buffer.from([0xff, 0x20]), Buffer.alloc(65537, 65)]) {
    const result = run(input);
    assert.equal(result.status, 2);
    assert.equal(result.stdout, '');
    assert.ok(result.stderr.length < 60);
  }
});
