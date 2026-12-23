#!/usr/bin/env node
// One response on stdin. No file paths or trace contents in diagnostics.
import { inspectTrace } from '../_build/js/release/build/inspector/inspector.js';

const limit = 65536;
async function run() {
  const blocks = [];
  let size = 0;
  for await (const block of process.stdin) {
    size += block.length;
    if (size > limit) {
      console.error('Trace exceeds 65536 bytes.');
      return 2;
    }
    blocks.push(block);
  }
  const decoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true });
  let input;
  try {
    input = decoder.decode(Buffer.concat(blocks));
  } catch {
    console.error('Expected UTF-8 without a byte order mark.');
    return 2;
  }
  const report = JSON.parse(inspectTrace(input));
  if (!report.ok) {
    const { line, message } = report.failure;
    console.error((line ? 'Line ' + line + ' — ' : '') + message);
    return 2;
  }
  console.log(JSON.stringify(report, null, 2));
  return 0;
}
try {
  process.exitCode = await run();
} catch {
  console.error('Could not read this response.');
  process.exitCode = 1;
}
