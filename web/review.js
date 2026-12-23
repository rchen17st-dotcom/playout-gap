// The packer supplies the compiled MoonBit module and the shipped example.
const el = id => document.getElementById(id);
const make = (tag, label, cls) => {
  const node = document.createElement(tag);
  if (label !== undefined) node.textContent = label;
  if (cls) node.className = cls;
  return node;
};
const presets = {
  full: sample, stop: sample.filter(m => m.kind !== 'play_stop'),
  late: sample.map(m => ({ ...m, ms: ({interrupt:315, cancel:350})[m.kind] ?? m.ms })),
  zero: sample.map(m => ({ ...m, ms: ['cancel','play_stop'].includes(m.kind) ? 900 : m.ms }))
};
const labels = [
  ['to_chunk', 'First data', 'user_end', 'first_chunk', 'From the end of the user turn to the first audio data.'],
  ['buffering', 'Buffering', 'first_chunk', 'play_start', 'From the first packet to the first rendered output.'],
  ['response', 'Reply starts', 'user_end', 'play_start', 'Wait for ordinary playback, including client buffering.'],
  ['to_cancel', 'Request stop', 'interrupt', 'cancel', 'From detecting an interruption to the stop request.'],
  ['drain', 'After request', 'cancel', 'play_stop', 'Time from a stop request during playback to the last render boundary.'],
  ['tail', 'Total tail', 'interrupt', 'play_stop', 'Time from an interruption during playback to the last render boundary.']
];
const notes = {
  play_after_cancel: 'Playback started after a stop request. Check whether the renderer discarded queued data.',
  interrupt_before_play: 'The interruption preceded playback. Ordinary response and tail timings are withheld.',
  cancel_after_stop: 'The stop request came after the render ended. There is no measured drain.',
  missing_cancel: 'No stop request was recorded. The tail cannot be split into two parts.',
  cancel_without_interrupt: 'A stop was requested without an interruption marker.'
};
let active = null, version = 0;
function idle(message) {
  el('save').disabled = true;
  el('output').hidden = true;
  el('problem').textContent = message;
  el('problem').hidden = !message;
  el('headline').textContent = '';
  for (const key of ['timeline','records','origin','story','findings','readout']) el(key).replaceChildren();
  active = null;
}
function summarize(m) {
  const findings = m.findings;
  const title = el('headline'), story = el('story');
  if (findings.includes('play_after_cancel')) {
    title.textContent = 'Playback started after cancellation.';
  } else if (findings.includes('interrupt_before_play')) {
    title.textContent = 'The interruption came first.';
  } else if (m.tail_ms != null) {
    title.textContent = m.tail_ms === 0 ? 'Playback stopped on the same tick.' :
      m.tail_ms + ' ms from interruption to stop';
  } else if (findings.includes('missing_play_stop')) {
    title.textContent = 'Playback stop is unconfirmed.';
  } else {
    title.textContent = m.response_ms != null ? m.response_ms + ' ms before playback' : 'Partial timing evidence';
  }
  const parts = [];
  if (m.response_ms != null && m.tail_ms != null) parts.push('Playback began after ' + m.response_ms + ' ms.');
  if (m.to_cancel_ms != null) parts.push('The stop request took ' + m.to_cancel_ms + ' ms.');
  if (m.drain_ms != null) parts.push('Rendering continued for ' + m.drain_ms + ' ms after the request.');
  if (m.tail_ms == null) parts.push('The available events do not establish an interruption tail.');
  story.textContent = parts.join(' ');
}
function render(report, kind) {
  active = report;
  const m = report.measurement;
  el('output').hidden = false;
  el('save').disabled = false;
  el('context').textContent = kind + '  /  Single response';
  el('count').textContent = report.markers.length + ' of 6 markers';
  el('origin').textContent = 'Session ' + m.session + '  ·  Turn ' + m.turn + '  ·  Clock ' + m.clock;
  summarize(m);
  const table = el('records');
  const markers = Object.create(null);
  for (const entry of [...report.markers].sort((a,b) => a.ms-b.ms || a.line-b.line)) {
    const row = make('tr');
    row.append(make('td',entry.kind),make('td',entry.ms),make('td',entry.line));
    markers[entry.kind] = { ...entry, row };
    table.append(row);
  }
  const times = report.markers.map(t => t.ms);
  const start = Math.min(...times);
  const range = Math.max(...times) - start;
  const total = Math.max(1, range);
  el('clock').textContent = 'Time from first marker (ms)';
  const scale = el('scale');
  scale.replaceChildren();
  for (let i=0; i<=4; i++) {
    const v = Math.round(range*i/4);
    scale.append(make('span', i === 0 ? '0' : range === 0 || range < 4 && i < 4 ? '' :
      v >= 1000000 ? '+' + (v/1000000).toFixed(1) + 'M' : v >= 10000 ? '+' + Math.round(v/1000) + 'k' : '+' + v));
  }
  const chart = el('timeline');
  for (const [i, [key, label, a, b, explanation]] of labels.entries()) {
    const btn = make('button',undefined,'row' + (key === 'to_cancel' ? ' gap' : ''));
    const color = i < 3 ? 'var(--green)' : 'var(--rust)';
    const value = m[key+'_ms'];
    btn.id = key;
    btn.style.setProperty('--paint',color);
    const track = make('span',undefined,'track');
    if (value != null) {
      const bar = make('span',undefined,'interval' + (value === 0 ? ' dot' : ''));
      bar.style.left = 100*(markers[a].ms-start)/total + '%';
      bar.style.width = value === 0 ? '8px' : 100*value/total + '%';
      track.append(bar);
    }
    const duration = make('span',value != null ? value + ' ms' : 'Unknown','value');
    if (value >= 1000000) {
      duration.style.overflowWrap = 'anywhere';
      duration.style.fontSize = '11px';
    }
    btn.append(make('span',label,'name'),track,duration);
    btn.addEventListener('click', () => {
      for (const item of chart.children) {
        item.dataset.focus = String(item === btn);
        item.setAttribute('aria-pressed',String(item === btn));
      }
      const required = [a,b];
      if (key === 'drain' || key === 'tail') required.push('play_start');
      for (const e of Object.values(markers)) e.row.dataset.selected = String(required.includes(e.kind));
      const absent = required.filter(x => !markers[x]);
      const summary = value != null ?
        markers[b].ms + ' − ' + markers[a].ms + ' = ' + value + ' ms' :
        absent.length ? 'Missing ' + absent.join(', ') : 'Outside the playback interval';
      el('readout').replaceChildren(make('strong', summary + '. '),document.createTextNode(explanation));
    });
    chart.append(btn);
  }
  el('tail').click();
  const findingList = el('findings');
  for (const issue of m.findings) {
    const note = notes[issue] ?? 'No ' + issue.replace('missing_','') + ' marker was provided.';
    findingList.append(make('li', note));
  }
  if (m.duplicates) findingList.append(make('li',m.duplicates + ' repeated marker(s) ignored. The event log shows each first occurrence.'));
}
function select(id) {
  for (const btn of el('choices').children) btn.setAttribute('aria-pressed',String(id === btn.dataset.sample));
}
function inspect(text, name, id, imported = false) {
  version++;
  select(id);
  idle('');
  if (!imported) el('input').value = text;
  if (new TextEncoder().encode(text).length > 65536) {
    idle('The trace exceeds 64 KiB. Keep only one reply.');
    return;
  }
  try {
    const report = JSON.parse(inspectTrace(text));
    if (!report.ok) {
      const {line,message} = report.failure;
      const remedy = imported ? 'Correct the source file and open it again.' : 'Edit the trace and inspect it again.';
      idle((line ? 'Line ' + line + ' — ' : '') + message + '. ' + remedy);
      return;
    }
    render(report, name);
    if (imported) el('input').value = text;
  } catch {
    idle('The trace could not be processed. Check its format and try again.');
  }
}
function editor(show) {
  el('edit').hidden = !show;
  el('editButton').setAttribute('aria-expanded',String(show));
}
function example(btn) {
  const id = btn.dataset.sample;
  inspect(presets[id].map(m=>JSON.stringify(m)).join('\n'), 'Sample · ' + btn.textContent, id);
}
for (const btn of el('choices').children) btn.addEventListener('click', () => example(btn));
el('editButton').addEventListener('click', () => editor(el('edit').hidden));
el('dismiss').addEventListener('click', () => editor(false));
el('input').addEventListener('input', () => {
  version++;
  select('');
  idle('Your trace has changed. Choose Inspect trace to recompute the timings.');
});
el('apply').addEventListener('click', () => {
  inspect(el('input').value,'Edited trace');
  if (active) editor(false);
});
el('file').addEventListener('change', async e => {
  const file = e.target.files[0];
  if (!file) return;
  e.target.value = '';
  const current = ++version;
  editor(false);
  select('');
  el('input').value = '';
  idle('');
  if (file.size > 65536) return idle('The file exceeds 64 KiB. Keep only one reply.');
  try {
    const buffer = await file.arrayBuffer();
    if (current !== version) return;
    const text = new TextDecoder('utf-8',{ fatal:true, ignoreBOM:true }).decode(buffer);
    inspect(text,'Local trace',undefined,true);
  } catch {
    if (current === version) idle('Could not read a UTF-8 event file.');
  }
});
el('save').addEventListener('click', () => {
  if (!active) return;
  const blob = new Blob([JSON.stringify(active,null,2)],{type:'application/json'});
  const link = make('a');
  link.href = URL.createObjectURL(blob);
  link.download = 'playout-report.json';
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href),3000);
});
example(el('choices').firstElementChild);
