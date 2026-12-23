import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';

const file = path => readFileSync(new URL(path,import.meta.url));
const page = file('../_build/offline/Playout-Gap.html').toString('utf8');

test('standalone page embeds the just-built inspector and the real example', async () => {
  const moduleURL = page.match(/from '(data:text\/javascript;base64,[^']+)'/)[1];
  const hash = data => createHash('sha256').update(data).digest('hex');
  assert.equal(hash(Buffer.from(moduleURL.split(',')[1],'base64')),
    hash(file('../_build/js/release/build/inspector/inspector.js')));
  const sample = JSON.parse(page.match(/const sample = (\[.*\]);/)[1]);
  const {inspectTrace} = await import(moduleURL);
  const text = sample.map(m => JSON.stringify(m)).join('\n');
  assert.equal(text, file('../examples/reply.jsonl').toString('utf8').trimEnd());
  const report = JSON.parse(inspectTrace(text));
  assert.equal(report.measurement.tail_ms,250);
  assert.equal(report.markers[5].line,6);
  assert.doesNotMatch(page,/@(?:SAMPLE|ENGINE|REVIEW)@/);
  assert.match(page,/default-src 'none'/);
  assert.doesNotMatch(page,/<(?:script|img|iframe|link)\b[^>]*\b(?:src|href)=["']https?:/i);
});
