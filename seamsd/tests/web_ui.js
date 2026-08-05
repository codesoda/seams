#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

class MockNode {
  constructor(tag = 'div') {
    this.tag = tag;
    this.children = [];
    this.listeners = {};
    this.className = '';
    this.textContent = '';
    this.dataset = {};
    this.hidden = false;
    this.attributes = {};
    this.classList = {
      add: (...names) => names.forEach(name => this.addClass(name)),
      remove: (...names) => names.forEach(name => this.removeClass(name)),
    };
  }

  addClass(name) {
    const names = new Set(this.className.split(/\s+/).filter(Boolean));
    names.add(name);
    this.className = [...names].join(' ');
  }

  removeClass(name) {
    this.className = this.className
      .split(/\s+/)
      .filter(value => value && value !== name)
      .join(' ');
  }

  append(...children) {
    this.children.push(...children);
  }

  replaceChildren(...children) {
    this.children = [...children];
  }

  insertBefore(child, reference) {
    const index = this.children.indexOf(reference);
    if (index < 0) this.children.push(child);
    else this.children.splice(index, 0, child);
  }

  addEventListener(name, listener) {
    this.listeners[name] = listener;
  }

  setAttribute(name, value) {
    this.attributes[name] = String(value);
  }
}

const nodes = new Map();
const nodeFor = selector => {
  if (!nodes.has(selector)) nodes.set(selector, new MockNode(selector));
  return nodes.get(selector);
};
const storage = {};

class MockEventSource {
  addEventListener() {}
}

const context = vm.createContext({
  console,
  Date,
  JSON,
  Object,
  Array,
  Math,
  Promise,
  URLSearchParams,
  setInterval: () => 0,
  localStorage: {
    getItem: key => storage[key] ?? null,
    setItem: (key, value) => { storage[key] = value; },
  },
  document: {
    querySelector: nodeFor,
    createElement: tag => new MockNode(tag),
    createTextNode: text => ({ tag: '#text', textContent: String(text) }),
    addEventListener: () => {},
  },
  EventSource: MockEventSource,
  fetch: async url => {
    if (url.startsWith('/api/artifact?')) {
      return {
        ok: true,
        json: async () => ({ content: '# Full seam plan\n', truncated: false }),
        text: async () => '',
      };
    }
    return {
      ok: true,
      json: async () => url.endsWith('/api/stages')
        ? { columns: ['Planning'], stages: [{ stage: 'planning', column: 'Planning' }] }
        : { projects: {} },
    };
  },
});

const script = fs.readFileSync(new URL('../src/assets/app.js', `file://${__filename}`), 'utf8');
vm.runInContext(script, context, { filename: 'app.js' });

context.fixture = {
  id: '/repo',
  name: 'demo',
  status: 'active',
  pulse: true,
  stage: 'planning',
  column: 'Planning',
  worktree: '/repo',
  project_root: '/repo',
  seams_version: '1.0.0',
  last_activity: '2026-08-03T00:00:00Z',
  stage_started: '2026-08-03T00:00:00Z',
  current_seam: { id: 'new', title: 'Newest seam', stage: 'planning' },
  seams: [
    {
      id: 'old', title: 'Older seam', stage: 'planning', state: 'in_flight',
      display_status: 'planning', tier: '2', kind: 'implementation', checklist: 'CH-001',
      plan: 'docs/old-plan.md', first_seen: '2026-08-01T00:00:00Z',
      last_activity: '2026-08-01T00:00:00Z',
    },
    {
      id: 'new', title: 'Newest seam', stage: 'planning', state: 'in_flight',
      report: 'docs/new-report.md', first_seen: '2026-08-02T00:00:00Z',
      last_activity: '2026-08-02T00:00:00Z',
    },
  ],
  recent_events: [
    { ts: '2026-08-02T00:00:00Z', kind: 'state', summary: 'new seam event', seam: 'new', detail: {} },
    { ts: '2026-08-03T00:00:00Z', kind: 'message', summary: 'latest old seam message', seam: 'old', detail: {} },
    { ts: '2026-07-31T00:00:00Z', kind: 'message', summary: 'stale old seam message', seam: 'old', detail: { stale: true } },
    {
      ts: '2026-08-04T00:00:00Z', kind: 'state', summary: 'verification passed', seam: 'old',
      detail: { event: 'verify', run_id: 'verify-1', exit: 0, duration_secs: 2, evidence: 'evidence/verify-1.log', output_tail: 'ok' },
    },
  ],
  counters: { events: 2, verifies: 0, records: 0, terminal: 0 },
  review_rounds: 0,
  completed_sessions: [],
};

vm.runInContext("columns=['Planning'];stageColumns={planning:'Planning'}", context);
context.lane = vm.runInContext('renderLane(fixture, 0)', context);
assert.equal(context.lane.className.includes('collapsed'), false);
const header = context.lane.children[0];
const toggle = header.children[0];
assert.equal(toggle.attributes['aria-expanded'], 'true');
toggle.listeners.click();
assert.equal(JSON.parse(storage['seamsd.collapsed-projects.v1'])['/repo'], true);

context.collapsedLane = vm.runInContext('renderLane(fixture, 0)', context);
assert.equal(context.collapsedLane.className.includes('collapsed'), true);
const compact = context.collapsedLane.children[1];
assert.equal(compact.className, 'lane-compact');
assert.equal(compact.children[0].textContent, 'planning');
assert.equal(compact.children[2].textContent, 'Newest seam');
assert.equal(compact.children[3].textContent, 'verification passed');
assert.equal(context.collapsedLane.children.at(-1).hidden, true);
// A collapsed lane hides its cards, so the compact row carries the current
// seam's live counter in their place.
assert.equal(compact.children[1].className, 'compact-runtime');
assert.equal(compact.children[1].dataset.runtimeSince, '2026-08-02T00:00:00Z');
compact.children[1].textContent = 'stale';
vm.runInContext('tick()', context);
assert.match(compact.children[1].textContent, /^(\d+d )?(\d+:)?[0-5]\d:[0-5]\d$/);

// Without a current seam the cell stays empty so the compact grid keeps its
// column alignment.
context.laneless = { ...context.fixture, current_seam: null };
const lanelessCompact = vm.runInContext('renderCompact(laneless)', context);
assert.equal(lanelessCompact.children[1].className, 'compact-runtime');
assert.equal(lanelessCompact.children[1].textContent, '');
assert.equal(lanelessCompact.children[2].textContent, '2 seams');

// Runtime counters. duration() is asserted against fixed endpoints so the
// wall clock cannot make the suite flaky; live counters are asserted by shape.
const durationOf = (from, to) =>
  vm.runInContext(`duration(${JSON.stringify(from)}, ${JSON.stringify(to)})`, context);
assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-01T00:00:09Z'), '00:09');
assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-01T00:59:09Z'), '59:09');
assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-01T01:02:03Z'), '1:02:03');
assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-03T03:04:05Z'), '2d 3:04:05');
assert.equal(durationOf('2026-08-01T00:00:09Z', '2026-08-01T00:00:00Z'), '00:00');

const LIVE = /^(\d+d )?(\d+:)?[0-5]\d:[0-5]\d$/;
context.runningSeam = context.fixture.seams[0];
context.finishedSeam = {
  id: 'shipped', title: 'Shipped seam', stage: 'done', state: 'shipped',
  first_seen: '2026-08-01T00:00:00Z', last_activity: '2026-08-01T01:02:03Z',
};
context.untrackedSeam = {
  id: 'untracked', title: 'Pre-runtime seam', stage: 'planning', state: 'in_flight',
  last_activity: '2026-08-01T00:00:00Z',
};
const runtimeBadge = expression => {
  const badges = vm.runInContext(expression, context).children[1];
  const badge = badges.children.at(-1);
  assert.ok(badge.className.includes('runtime'), 'runtime badge is the last card badge');
  return badge;
};
const liveBadge = runtimeBadge('renderCard(fixture, runningSeam)');
assert.match(liveBadge.textContent, LIVE);
assert.equal(liveBadge.dataset.runtimeSince, '2026-08-01T00:00:00Z');
// A finished seam freezes at its total instead of counting on forever.
const frozenBadge = runtimeBadge('renderCard(fixture, finishedSeam)');
assert.equal(frozenBadge.textContent, '1:02:03');
assert.equal(frozenBadge.dataset.runtimeSince, undefined);
// A seam that predates start tracking reports unknown, never a false zero.
const unknownBadge = runtimeBadge('renderCard(fixture, untrackedSeam)');
assert.equal(unknownBadge.textContent, '--:--');
assert.equal(unknownBadge.dataset.runtimeSince, undefined);

// Only live counters tick, and ticking rewrites text without a re-render.
liveBadge.textContent = 'stale';
frozenBadge.textContent = 'frozen';
vm.runInContext('tick()', context);
assert.match(liveBadge.textContent, LIVE);
assert.equal(frozenBadge.textContent, 'frozen');
assert.match(script, /setInterval\(tick, 1000\)/);

vm.runInContext('openDrawer(fixture)', context);
const drawer = nodeFor('#drawer-content');
const seamSection = drawer.children.find(node =>
  node.className === 'drawer-section' && node.children[0]?.textContent === 'Seams');
assert.ok(seamSection, 'seam section rendered');
const rows = seamSection.children.slice(1);
assert.equal(rows.length, 2);
assert.match(rows[0].children[1].textContent, /^old /);
assert.match(rows[1].children[1].textContent, /^new /);
assert.ok(rows[0].children[0].textContent, 'most recent message timestamp rendered on left');

vm.runInContext('openDrawer(fixture, fixture.seams[0])', context);
const labels = drawer.children.filter(node => node.className === 'context-label');
assert.deepEqual(labels.map(node => node.textContent), ['Seam-specific', 'Project / worktree']);
const artifactSection = drawer.children.find(node =>
  node.className === 'drawer-section' && node.children[0]?.textContent === 'Seam artifacts');
const verificationSection = drawer.children.find(node =>
  node.className === 'drawer-section' && node.children[0]?.textContent === 'Seam verifications');
assert.ok(artifactSection, 'seam artifact section rendered');
assert.ok(verificationSection, 'seam verification section rendered');
const detailCells = drawer.children.find(node => node.className === 'detail-grid').children;
const runningCell = detailCells.find(cell => cell.children[0].textContent === 'Running for');
assert.ok(runningCell, 'drawer labels the counter as running for an unfinished seam');
assert.match(runningCell.children[1].textContent, LIVE);
assert.equal(runningCell.children[1].dataset.runtimeSince, '2026-08-01T00:00:00Z');
assert.ok(detailCells.some(cell => cell.children[0].textContent === 'Started'));
assert.equal(verificationSection.children[1].className, 'verification');
assert.equal(verificationSection.children[1].children.at(-1).textContent, 'ok');
const artifactButton = artifactSection.children[1].children[0];
assert.match(artifactButton.children[1].textContent, /Seam plan/);

assert.match(script, /new EventSource\(["']\/api\/events["']\)/);
assert.match(script, /source\.addEventListener\(["']reload["'],\s*load\)/);

(async () => {
  await artifactButton.listeners.click();
  const drawerPanel = nodeFor('#drawer');
  assert.ok(drawerPanel.className.includes('artifact-open'));
  assert.equal(drawer.children[0].className, 'artifact-viewer');
  assert.equal(drawer.children[0].children.at(-1).textContent, '# Full seam plan\n');
  console.log('web UI behavior: PASS');
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
