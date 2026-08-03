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
      plan: 'docs/old-plan.md', last_activity: '2026-08-01T00:00:00Z',
    },
    {
      id: 'new', title: 'Newest seam', stage: 'planning', state: 'in_flight',
      report: 'docs/new-report.md', last_activity: '2026-08-02T00:00:00Z',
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
assert.equal(context.collapsedLane.children[1].className, 'lane-compact');
assert.equal(context.collapsedLane.children[1].children[0].textContent, 'planning');
assert.equal(context.collapsedLane.children[1].children[1].textContent, 'Newest seam');
assert.equal(context.collapsedLane.children[1].children[2].textContent, 'verification passed');
assert.equal(context.collapsedLane.children.at(-1).hidden, true);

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
