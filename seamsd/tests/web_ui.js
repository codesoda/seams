#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

let documentMock;

class MockNode {
  constructor(tag = 'div') {
    this.tag = tag;
    this.tagName = String(tag).toUpperCase();
    this.children = [];
    this.listeners = {};
    this.className = '';
    this.textContent = '';
    this.dataset = {};
    this.hidden = false;
    this.attributes = {};
    this.parentNode = null;
    this.scrollLeft = 0;
    this.scrollTop = 0;
    this.offsetLeft = 0;
    this.id = '';
    this.tabIndex = 0;
    this.type = '';
    this.classList = {
      add: (...names) => names.forEach(name => this.addClass(name)),
      remove: (...names) => names.forEach(name => this.removeClass(name)),
      contains: name => this.className.split(/\s+/).includes(name),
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
    for (const child of children) {
      if (child && typeof child === 'object') {
        child.parentNode = this;
        if (child.className?.split(/\s+/).includes('column')) {
          child.offsetLeft = this.children.length * 220;
        }
      }
      this.children.push(child);
    }
  }

  replaceChildren(...children) {
    for (const child of this.children) {
      if (child && typeof child === 'object') child.parentNode = null;
    }
    this.children = [];
    this.append(...children);
  }

  insertBefore(child, reference) {
    const index = this.children.indexOf(reference);
    child.parentNode = this;
    if (index < 0) this.children.push(child);
    else this.children.splice(index, 0, child);
  }

  addEventListener(name, listener) {
    this.listeners[name] = listener;
  }

  setAttribute(name, value) {
    this.attributes[name] = String(value);
  }

  getAttribute(name) {
    return this.attributes[name] ?? null;
  }

  removeAttribute(name) {
    delete this.attributes[name];
  }

  focus() {
    if (!documentMock.contains(this)) {
      throw new Error('cannot focus a detached mock node');
    }
    documentMock.activeElement = this;
  }
}

const nodes = new Map();
const nodeFor = selector => {
  if (!nodes.has(selector)) {
    const tags = {
      '#board': 'div',
      '#summary': 'div',
      '#status': 'div',
      '#drawer': 'aside',
      '#scrim': 'div',
      '#drawer-content': 'div',
      '#drawer-close': 'button',
      '.connection': 'div',
      '#connection-text': 'span',
    };
    nodes.set(selector, new MockNode(tags[selector] || 'div'));
  }
  return nodes.get(selector);
};
const storage = {};
const documentListeners = {};

documentMock = {
  activeElement: null,
  querySelector: nodeFor,
  createElement: tag => new MockNode(tag),
  createTextNode: text => ({ tag: '#text', textContent: String(text), children: [] }),
  addEventListener: (name, listener) => {
    documentListeners[name] = listener;
  },
  contains: node => {
    const roots = [nodeFor('#board'), nodeFor('#drawer')];
    for (let current = node; current; current = current.parentNode) {
      if (roots.includes(current)) return true;
    }
    return false;
  },
};

const eventSources = [];
class MockEventSource {
  constructor(url) {
    this.url = url;
    this.listeners = {};
    eventSources.push(this);
  }

  addEventListener(name, listener) {
    this.listeners[name] = listener;
  }
}

const CANONICAL_COLUMNS = [
  'Planning',
  'Review',
  'Implementing',
  'Verifying',
  'Shipping',
  'Done',
];
const STAGE_TABLE = {
  columns: CANONICAL_COLUMNS,
  stages: [
    { stage: 'scoping', column: 'Planning' },
    { stage: 'planning', column: 'Planning' },
    { stage: 'plan-review', column: 'Review' },
    { stage: 'implementing', column: 'Implementing' },
    { stage: 'verifying', column: 'Verifying' },
    { stage: 'e2e-verifying', column: 'Verifying' },
    { stage: 'reporting', column: 'Shipping' },
    { stage: 'report-reviewing', column: 'Shipping' },
    { stage: 'merging', column: 'Shipping' },
    { stage: 'ci-watching', column: 'Verifying' },
    { stage: 'done', column: 'Done' },
  ],
};

let apiProjects = {};
let artifactPayload = { content: '# Full seam plan\n', truncated: false };
const fetchCalls = [];

const context = vm.createContext({
  console,
  Date,
  JSON,
  Object,
  Array,
  Math,
  Number,
  Promise,
  URLSearchParams,
  setInterval: () => 0,
  requestAnimationFrame: callback => callback(),
  localStorage: {
    getItem: key => storage[key] ?? null,
    setItem: (key, value) => {
      storage[key] = value;
    },
  },
  document: documentMock,
  EventSource: MockEventSource,
  fetch: async url => {
    fetchCalls.push(url);
    if (url.startsWith('/api/artifact?')) {
      return {
        ok: true,
        json: async () => artifactPayload,
        text: async () => '',
      };
    }
    return {
      ok: true,
      json: async () =>
        url.endsWith('/api/stages') ? STAGE_TABLE : { projects: apiProjects },
    };
  },
});

const appPath = path.join(__dirname, '../src/assets/app.js');
const cssPath = path.join(__dirname, '../src/assets/app.css');
const htmlPath = path.join(__dirname, '../src/assets/index.html');
const stagesPath = path.join(__dirname, '../src/stages.rs');
const script = fs.readFileSync(appPath, 'utf8');
const css = fs.readFileSync(cssPath, 'utf8');
const html = fs.readFileSync(htmlPath, 'utf8');
const stagesSource = fs.readFileSync(stagesPath, 'utf8');
// Reproduce the relevant index.html ancestry so drawer focus restoration can
// traverse from the aside to dynamically rendered controls.
nodeFor('#drawer').append(nodeFor('#drawer-close'), nodeFor('#drawer-content'));
vm.runInContext(script, context, { filename: 'app.js' });

const evaluate = expression => vm.runInContext(expression, context);
const clone = value => JSON.parse(JSON.stringify(value));
const text = node => {
  if (!node || typeof node !== 'object') return '';
  return `${node.textContent || ''}${(node.children || []).map(text).join('')}`;
};
const descendants = (root, predicate) => {
  const matches = [];
  const visit = node => {
    if (!node || typeof node !== 'object') return;
    if (predicate(node)) matches.push(node);
    for (const child of node.children || []) visit(child);
  };
  visit(root);
  return matches;
};
const hasClass = (node, className) =>
  node.className?.split(/\s+/).includes(className);
const byClass = (root, className) =>
  descendants(root, node => hasClass(node, className));
const sectionNamed = (root, title) =>
  descendants(
    root,
    node => hasClass(node, 'drawer-section') && text(node.children[0]) === title,
  )[0];
const click = async node => {
  assert.ok(node?.listeners?.click, `expected click listener on ${node?.className || node?.tag}`);
  return node.listeners.click({
    currentTarget: node,
    target: node,
    stopPropagation() {},
  });
};
const flush = () => new Promise(resolve => setImmediate(resolve));

function seam(overrides) {
  return {
    id: 'seam',
    title: 'Seam',
    stage: 'planning',
    state: 'in_flight',
    display_status: 'planning',
    tier: '2',
    kind: 'implementation',
    checklist: 'CH-001',
    commit: null,
    plan: null,
    report: null,
    first_seen: '2026-08-01T00:00:00Z',
    last_activity: '2026-08-01T01:00:00Z',
    ...overrides,
  };
}

function completedSession(overrides = {}) {
  return {
    started: '2026-07-01T00:00:00Z',
    completed: '2026-07-31T00:00:00Z',
    final_stage: 'done',
    counters: { events: 7, verifies: 2, records: 1, terminal: 1 },
    seams: [],
    summary: { summary: 'Session completed' },
    ...overrides,
  };
}

function assertBackendFixtureShape(project) {
  assert.ok(project.first_seen, 'Project.first_seen is required');
  if (project.git) assert.ok(project.git.refreshed_at, 'GitDetail.refreshed_at is required');
  for (const session of project.completed_sessions) {
    assert.ok(session.final_stage, 'CompletedSession.final_stage is required');
    assert.ok(session.counters, 'CompletedSession.counters is required');
    assert.ok(Object.hasOwn(session, 'summary'), 'CompletedSession.summary is required');
    for (const item of session.seams) {
      const started = new Date(session.started).getTime();
      const completed = new Date(session.completed).getTime();
      const activity = new Date(item.last_activity).getTime();
      assert.ok(activity >= started && activity <= completed, 'archived seam activity stays within its session');
      if (item.first_seen) {
        const firstSeen = new Date(item.first_seen).getTime();
        assert.ok(firstSeen >= started && firstSeen <= activity, 'archived seam start stays within its session');
      }
    }
  }
}

function projectFixture(overrides = {}) {
  return {
    id: '/repo',
    name: 'demo',
    first_seen: '2026-07-01T00:00:00Z',
    status: 'active',
    pulse: true,
    stage: 'implementing',
    column: 'Implementing',
    worktree: '/repo',
    project_root: '/repo',
    plan_title: 'Release the board',
    seams_version: '1.0.0',
    session_started: '2026-08-01T00:00:00Z',
    last_activity: '2026-08-13T00:00:00Z',
    stage_started: '2026-08-10T00:00:00Z',
    current_seam: { id: 'active', title: 'Active seam', stage: 'implementing' },
    seams: [
      seam({
        id: 'active',
        title: 'Active seam',
        stage: 'implementing',
        plan: 'docs/active-plan.md',
        first_seen: '2026-08-10T00:00:00Z',
        last_activity: '2026-08-10T02:00:00Z',
      }),
      seam({
        id: 'repeat',
        title: 'Current repeat',
        stage: 'reporting',
        state: 'shipped',
        display_status: 'shipped',
        plan: 'docs/current-repeat.md',
        first_seen: '2026-08-11T00:00:00Z',
        last_activity: '2026-08-12T00:00:00Z',
      }),
      seam({
        id: 'done-stage',
        title: 'Done by stage',
        stage: 'done',
        state: 'complete',
        display_status: 'complete',
        first_seen: '2026-08-10T00:00:00Z',
        last_activity: '2026-08-11T00:00:00Z',
      }),
    ],
    recent_events: [
      {
        ts: '2026-08-10T02:00:00Z',
        kind: 'state',
        summary: 'active seam event',
        seam: 'active',
        agent: 'specialist-a',
        detail: {},
      },
      {
        ts: '2026-08-10T03:00:00Z',
        kind: 'state',
        summary: 'verification passed',
        seam: 'active',
        agent: 'specialist-a',
        detail: {
          event: 'verify',
          run_id: 'verify-1',
          exit: 0,
          duration_secs: 2,
          evidence: 'evidence/verify-1.log',
          output_tail: 'ok',
        },
      },
      {
        ts: '2026-08-12T01:00:00Z',
        kind: 'message',
        summary: 'current reused event',
        seam: 'repeat',
        agent: 'specialist-b',
        detail: {},
      },
    ],
    counters: { events: 9, verifies: 2, records: 1, terminal: 2 },
    review_rounds: 1,
    git: {
      branch: 'feature/board',
      upstream: 'origin/feature/board',
      refreshed_at: '2026-08-13T00:00:00Z',
      ahead: 1,
      behind: 0,
      added: 12,
      removed: 3,
      files: [
        {
          path: 'seamsd/src/assets/app.js',
          staged: false,
          unstaged: true,
          untracked: false,
          added: 12,
          removed: 3,
        },
      ],
    },
    completed_sessions: [
      completedSession({
        summary: { summary: 'Released July session' },
        seams: [
          seam({
            id: 'research',
            title: 'Research result',
            state: 'research_done',
            display_status: 'research done',
            first_seen: '2026-07-10T00:00:00Z',
            last_activity: '2026-07-30T00:00:00Z',
          }),
          seam({
            id: 'repeat',
            title: 'Archived repeat',
            stage: 'done',
            state: 'shipped',
            display_status: 'shipped',
            plan: 'archive/repeat-plan.md',
            report: 'archive/repeat-report.md',
            first_seen: '2026-07-05T00:00:00Z',
            last_activity: '2026-07-29T00:00:00Z',
          }),
          seam({
            id: 'super',
            title: 'Superseded work',
            state: 'superseded',
            display_status: 'superseded',
            first_seen: '2026-07-04T00:00:00Z',
            last_activity: '2026-07-28T00:00:00Z',
          }),
          seam({
            id: 'archived-active',
            title: 'Archived non-terminal',
            state: 'in_flight',
            first_seen: '2026-07-03T00:00:00Z',
            last_activity: '2026-07-27T00:00:00Z',
          }),
        ],
      }),
      completedSession({
        started: '2026-06-01T00:00:00Z',
        completed: '2026-06-30T00:00:00Z',
        counters: { events: 3, verifies: 0, records: 0, terminal: 1 },
        summary: { summary: 'Released June session' },
        seams: [
          seam({
            id: 'repeat',
            title: 'Older archived repeat',
            stage: 'done',
            state: 'shipped',
            display_status: 'shipped',
            first_seen: '2026-06-05T00:00:00Z',
            last_activity: '2026-06-29T00:00:00Z',
          }),
        ],
      }),
    ],
    ...overrides,
  };
}

(async () => {
  // Allow the app's eager empty load to settle, then install a realistic daemon
  // snapshot through the same API path used by SSE reloads.
  await flush();
  const fixture = projectFixture();
  assertBackendFixtureShape(fixture);
  apiProjects = { [fixture.id]: fixture };
  await evaluate('load()');

  // The backend remains the canonical six-column workflow. Coordinator is not
  // introduced into stages.rs or /api/stages.
  const columnsBlock = stagesSource.match(/pub const COLUMNS:[\s\S]*?\];/)[0];
  const rustColumns = [...columnsBlock.matchAll(/"([^"]+)"/g)].map(match => match[1]);
  assert.deepEqual(rustColumns, CANONICAL_COLUMNS);
  assert.doesNotMatch(stagesSource, /"Coordinator"/);
  assert.deepEqual(STAGE_TABLE.columns, CANONICAL_COLUMNS);

  // Completion is seam-specific and recognizes all four approved predicates.
  assert.equal(evaluate(`seamFinished({stage:'done',state:'in_flight'})`), true);
  assert.equal(evaluate(`seamFinished({stage:'planning',state:'shipped'})`), true);
  assert.equal(evaluate(`seamFinished({stage:'planning',state:'research_done'})`), true);
  assert.equal(evaluate(`seamFinished({stage:'planning',state:'superseded'})`), true);
  assert.equal(evaluate(`seamFinished({stage:'planning',state:'active',status:'done'})`), false);

  context.fixture = fixture;
  const beforeCurrentOrder = fixture.seams.map(item => item.id);
  const beforeArchiveOrder = fixture.completed_sessions[0].seams.map(item => item.id);
  const completed = evaluate('completedEntries(fixture)');
  assert.deepEqual(
    completed.map(entry => entry.seam.title),
    [
      'Current repeat',
      'Done by stage',
      'Research result',
      'Archived repeat',
      'Superseded work',
      'Older archived repeat',
    ],
  );
  assert.deepEqual(fixture.seams.map(item => item.id), beforeCurrentOrder);
  assert.deepEqual(fixture.completed_sessions[0].seams.map(item => item.id), beforeArchiveOrder);
  assert.equal(completed[0].source, 'current');
  assert.equal(completed[3].source, 'archived');
  assert.equal(completed[0].sessionCompleted, null);

  // Recency ties are resolved by session, seam ID, then stable key rather than
  // source-array order. Every archived seam timestamp remains within its real
  // backend session bounds.
  const tieFixture = projectFixture({
    seams: [
      seam({ id: 'zeta', title: 'Zeta', stage: 'done', last_activity: '2026-08-01T00:00:00Z' }),
      seam({ id: 'alpha', title: 'Alpha', stage: 'done', last_activity: '2026-08-01T00:00:00Z' }),
    ],
    completed_sessions: [
      completedSession({
        started: '2026-06-10T00:00:00Z',
        completed: '2026-07-02T00:00:00Z',
        seams: [
          seam({
            id: 'newer-session-tie',
            stage: 'done',
            first_seen: '2026-06-12T00:00:00Z',
            last_activity: '2026-06-20T00:00:00Z',
          }),
        ],
      }),
      completedSession({
        started: '2026-06-01T00:00:00Z',
        completed: '2026-07-01T00:00:00Z',
        seams: [
          seam({
            id: 'older-session-tie',
            stage: 'done',
            first_seen: '2026-06-02T00:00:00Z',
            last_activity: '2026-06-20T00:00:00Z',
          }),
        ],
      }),
    ],
  });
  assertBackendFixtureShape(tieFixture);
  context.tieFixture = tieFixture;
  assert.deepEqual(
    evaluate('completedEntries(tieFixture)').map(entry => entry.seam.id),
    ['alpha', 'zeta', 'newer-session-tie', 'older-session-tie'],
  );

  // Repeated seam IDs remain distinct across the current session and two
  // archives, and resolve only through session+ID keys.
  const repeated = completed.filter(entry => entry.seam.id === 'repeat');
  assert.equal(repeated.length, 3);
  assert.equal(new Set(repeated.map(entry => entry.key)).size, 3);
  context.archivedRepeatKey = repeated.find(
    entry => entry.sessionStarted === '2026-07-01T00:00:00Z',
  ).key;
  assert.equal(evaluate('resolveSeamEntry(fixture, archivedRepeatKey).source'), 'archived');
  assert.equal(
    evaluate('resolveSeamEntry(fixture, archivedRepeatKey).sessionStarted'),
    '2026-07-01T00:00:00Z',
  );

  // Seven UI positions render in exact order. Coordinator is a distinct first
  // cell, the six server columns follow, and Done contains only one seam card.
  const renderedBoard = nodeFor('#board');
  const boardScroll = byClass(renderedBoard, 'board-scroll')[0];
  const labels = byClass(boardScroll, 'column-labels')[0];
  assert.deepEqual(labels.children.map(text), ['Coordinator', ...CANONICAL_COLUMNS]);
  const lane = byClass(boardScroll, 'lane')[0];
  const laneGrid = byClass(lane, 'lane-grid')[0];
  const coordinatorCell = laneGrid.children[0];
  const carousel = laneGrid.children[1];
  assert.equal(hasClass(coordinatorCell, 'coordinator-column'), true);
  assert.deepEqual(carousel.children.map(cell => cell.dataset.column), CANONICAL_COLUMNS);
  assert.equal(carousel.scrollLeft, 440, 'first render scrolls to the active real column');
  assert.equal(byClass(lane, 'coordinator-card').length, 1);

  const coordinator = byClass(lane, 'coordinator-card')[0];
  assert.equal(coordinator.tag, 'button');
  assert.equal(coordinator.type, 'button');
  assert.equal(
    coordinator.attributes['aria-label'],
    'Open project and session details for demo',
  );
  assert.match(text(coordinator), /Coordinator/);
  assert.match(text(coordinator), /Release the board/);
  assert.match(text(coordinator), /Current: Active seam/);
  assert.match(text(coordinator), /Project active now/);
  assert.doesNotMatch(text(coordinator), /specialist-a|specialist-b/);

  const workflowCards = byClass(lane, 'workflow-card');
  assert.equal(workflowCards.length, 1);
  assert.equal(workflowCards[0].tag, 'button');
  assert.match(text(workflowCards[0]), /Active seam/);
  assert.equal(
    descendants(workflowCards[0], node => node.tag === 'div').length,
    0,
    'workflow buttons contain only valid phrasing descendants',
  );
  const doneCell = carousel.children.at(-1);
  assert.equal(byClass(doneCell, 'completed-card').length, 1);
  assert.equal(byClass(lane, 'completed-card').length, 1);
  assert.match(text(byClass(doneCell, 'completed-card')[0]), /Current repeat/);
  assert.doesNotMatch(text(byClass(doneCell, 'completed-card')[0]), /specialist|files|review/);
  const viewAll = byClass(doneCell, 'completed-more')[0];
  assert.equal(viewAll.tag, 'button');
  assert.equal(text(viewAll), '5 more completed · View all');
  assert.equal(
    viewAll.attributes['aria-label'],
    'View all 6 completed seams for demo',
  );
  assert.doesNotMatch(script, /show all on board/i);

  // Zero, one, and many completion states never expand the board.
  const zero = projectFixture({
    id: '/zero',
    name: 'zero',
    stage: 'plan-review',
    column: 'Review',
    current_seam: null,
    seams: [],
    recent_events: [
      {
        ts: '2026-08-13T00:00:00Z',
        kind: 'command',
        summary: 'seams route',
        stage: 'plan-review',
        agent: 'master-plan-reviewer',
        detail: {},
      },
    ],
    completed_sessions: [],
  });
  context.zero = zero;
  const zeroLane = evaluate('renderLane(zero, 1)');
  assert.equal(byClass(zeroLane, 'coordinator-card').length, 1);
  assert.equal(byClass(zeroLane, 'workflow-card').length, 0);
  assert.equal(byClass(zeroLane, 'master-plan-card').length, 1);
  assert.match(
    text(byClass(zeroLane, 'master-plan-card')[0]),
    /Release the board.*master plan.*plan-review.*master-plan-reviewer.*seams route/,
  );
  const zeroCarousel = byClass(zeroLane, 'workflow-carousel')[0];
  assert.equal(byClass(zeroCarousel.children[1], 'master-plan-card').length, 1);
  assert.equal(byClass(zeroLane, 'completed-card').length, 0);
  assert.equal(text(byClass(zeroLane, 'done-empty')[0]), 'No completed seams yet');
  assert.equal(byClass(zeroLane, 'completed-more').length, 0);

  const one = projectFixture({
    id: '/one',
    name: 'one',
    current_seam: null,
    seams: [],
    completed_sessions: [
      completedSession({
        seams: [
          seam({
            id: 'only',
            title: 'Only archived done',
            stage: 'done',
            first_seen: '2026-07-05T00:00:00Z',
            last_activity: '2026-07-30T00:00:00Z',
          }),
        ],
      }),
    ],
  });
  context.one = one;
  evaluate('projects[one.id] = one');
  const oneLane = evaluate('renderLane(one, 2)');
  const oneCard = byClass(oneLane, 'completed-card')[0];
  assert.equal(byClass(oneLane, 'completed-card').length, 1);
  assert.match(text(oneCard), /Only archived done/);
  assert.equal(byClass(oneLane, 'completed-more').length, 0);
  await click(oneCard);
  assert.equal(evaluate('drawerState.view'), 'seam');
  assert.equal(
    evaluate('resolveSeamEntry(projects[drawerState.projectId], drawerState.seamKey).source'),
    'archived',
  );
  assert.equal(text(nodeFor('#drawer-content').children[0]), '← Back to project details');
  await click(nodeFor('#drawer-content').children[0]);
  assert.equal(evaluate('drawerState.view'), 'project');
  evaluate('closeDrawer(false); delete projects[one.id]');

  // A completed session with zero terminal seams remains available from the
  // truthful project/session drawer even though Done correctly stays empty.
  const sessionOnly = projectFixture({
    id: '/session-only',
    name: 'session-only',
    current_seam: null,
    seams: [],
    completed_sessions: [
      completedSession({
        seams: [],
        counters: { events: 1, verifies: 0, records: 0, terminal: 1 },
        summary: { summary: 'Completed without seam snapshots' },
      }),
    ],
  });
  context.sessionOnly = sessionOnly;
  evaluate('projects[sessionOnly.id] = sessionOnly');
  const sessionOnlyLane = evaluate('renderLane(sessionOnly, 3)');
  assert.equal(byClass(sessionOnlyLane, 'completed-card').length, 0);
  await click(byClass(sessionOnlyLane, 'coordinator-card')[0]);
  const sessionOnlyDetails = sectionNamed(nodeFor('#drawer-content'), 'Completed sessions');
  assert.ok(sessionOnlyDetails);
  assert.match(text(sessionOnlyDetails), /Seams0/);
  assert.match(text(sessionOnlyDetails), /Completed without seam snapshots/);
  evaluate('closeDrawer(false); delete projects[sessionOnly.id]');

  // Unknown seam stages fall back to the first real workflow column, never
  // the Coordinator cell. A seamless session instead gets a distinct master-
  // plan activity card, not a synthetic seam card.
  const unknown = projectFixture({
    id: '/unknown',
    name: 'unknown',
    current_seam: null,
    seams: [seam({ id: 'mystery', title: 'Mystery', stage: 'future-stage' })],
    completed_sessions: [],
  });
  context.unknown = unknown;
  const unknownLane = evaluate('renderLane(unknown, 4)');
  const unknownCarousel = byClass(unknownLane, 'workflow-carousel')[0];
  assert.match(text(unknownCarousel.children[0]), /Mystery/);
  assert.doesNotMatch(text(byClass(unknownLane, 'coordinator-card')[0]), /Mystery/);
  assert.doesNotMatch(text(zeroLane), /Seam session/);

  // Collapse state and the compact current-seam runtime continue to work.
  const toggle = byClass(lane, 'lane-toggle')[0];
  assert.equal(toggle.attributes['aria-expanded'], 'true');
  assert.ok(toggle.attributes['aria-controls']);
  await click(toggle);
  assert.equal(JSON.parse(storage['seamsd.collapsed-projects.v1'])['/repo'], true);
  const collapsedLane = byClass(nodeFor('#board'), 'lane')[0];
  assert.equal(hasClass(collapsedLane, 'collapsed'), true);
  assert.equal(byClass(collapsedLane, 'lane-toggle')[0].attributes['aria-controls'], undefined);
  const compact = byClass(collapsedLane, 'lane-compact')[0];
  assert.ok(compact);
  assert.equal(byClass(collapsedLane, 'lane-grid').length, 0);
  assert.equal(text(byClass(compact, 'compact-seam')[0]), 'Active seam');
  assert.equal(byClass(compact, 'compact-runtime')[0].dataset.runtimeSince, '2026-08-10T00:00:00Z');
  await click(byClass(collapsedLane, 'lane-toggle')[0]);

  // Terminal compact lanes navigate to their completed seam, while an
  // untouched finished mobile carousel initially positions itself at Done.
  const compactDone = projectFixture({
    id: '/compact-done',
    name: 'compact-done',
    status: 'done',
    pulse: false,
    stage: 'done',
    column: 'Done',
    current_seam: { id: 'terminal', title: 'Terminal seam', stage: 'reporting' },
    seams: [
      seam({
        id: 'terminal',
        title: 'Terminal seam',
        stage: 'reporting',
        state: 'shipped',
        display_status: 'shipped',
        first_seen: '2026-08-12T00:00:00Z',
        last_activity: '2026-08-13T00:00:00Z',
      }),
    ],
    completed_sessions: [],
  });
  context.compactDone = compactDone;
  evaluate('projects[compactDone.id] = compactDone');
  const expandedDoneLane = evaluate('renderLane(compactDone, 5)');
  assert.equal(
    byClass(expandedDoneLane, 'workflow-carousel')[0].scrollLeft,
    1100,
    'finished mobile lane starts at Done',
  );
  evaluate('collapsedLanes[compactDone.id] = true');
  const compactDoneLane = evaluate('renderLane(compactDone, 5)');
  await click(byClass(compactDoneLane, 'lane-compact')[0]);
  assert.equal(evaluate('drawerState.view'), 'seam');
  assert.match(text(nodeFor('#drawer-content')), /Terminal seam/);
  assert.equal(text(nodeFor('#drawer-content').children[0]), '← Back to project details');
  evaluate('closeDrawer(false); delete projects[compactDone.id]; delete collapsedLanes[compactDone.id]');

  // Runtime counters retain live/frozen/unknown behavior and fixed formatting.
  const durationOf = (from, to) =>
    evaluate(`duration(${JSON.stringify(from)}, ${JSON.stringify(to)})`);
  assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-01T00:00:09Z'), '00:09');
  assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-01T00:59:09Z'), '59:09');
  assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-01T01:02:03Z'), '1:02:03');
  assert.equal(durationOf('2026-08-01T00:00:00Z', '2026-08-03T03:04:05Z'), '2d 3:04:05');
  assert.equal(durationOf('2026-08-01T00:00:09Z', '2026-08-01T00:00:00Z'), '00:00');
  const LIVE = /^(\d+d )?(\d+:)?[0-5]\d:[0-5]\d$/;
  context.running = fixture.seams[0];
  context.finished = fixture.seams[1];
  context.untracked = seam({ id: 'untracked', first_seen: null });
  const liveRuntime = evaluate('runtimeNode(running, "badge runtime")');
  const frozenRuntime = evaluate('runtimeNode(finished, "badge runtime")');
  const unknownRuntime = evaluate('runtimeNode(untracked, "badge runtime")');
  assert.match(liveRuntime.textContent, LIVE);
  assert.equal(liveRuntime.dataset.runtimeSince, context.running.first_seen);
  assert.equal(frozenRuntime.textContent, '1d 0:00:00');
  assert.equal(frozenRuntime.dataset.runtimeSince, undefined);
  assert.equal(unknownRuntime.textContent, '--:--');
  liveRuntime.textContent = 'stale';
  // Install the mock node in the context only after creating it in this realm.
  // vm globals can hold host objects and tick() only reads their dataset/text.
  context.runningNodeForTest = liveRuntime;
  evaluate('laneTickers.push(runningNodeForTest); tick()');
  assert.match(liveRuntime.textContent, LIVE);
  assert.match(script, /setInterval\(tick, 1000\)/);

  // Coordinator and project-header controls open truthful current-session
  // metadata plus preserved completed-session summaries and counters.
  const expandedLane = byClass(nodeFor('#board'), 'lane')[0];
  const expandedCoordinator = byClass(expandedLane, 'coordinator-card')[0];
  await click(expandedCoordinator);
  const drawer = nodeFor('#drawer-content');
  assert.equal(evaluate('drawerState.view'), 'project');
  assert.equal(nodeFor('#drawer').attributes['aria-hidden'], 'false');
  assert.equal(nodeFor('#drawer').attributes.inert, undefined);
  assert.equal(text(byClass(drawer, 'context-title')[0]), 'demo');
  const projectCells = byClass(drawer, 'detail-cell');
  const projectLabels = projectCells.map(cell => text(cell.children[0]));
  assert.ok(projectLabels.includes('Session started'));
  assert.ok(projectLabels.includes('Current events'));
  assert.ok(projectLabels.includes('Current verifications'));
  const projectSessions = sectionNamed(drawer, 'Completed sessions');
  assert.ok(projectSessions);
  const projectSessionRows = byClass(projectSessions, 'completed-session');
  assert.equal(projectSessionRows.length, 2);
  assert.match(text(projectSessionRows[0]), /Released July session/);
  assert.match(text(projectSessionRows[0]), /Events7/);
  assert.match(text(projectSessionRows[1]), /Released June session/);

  // Existing project seam ordering still uses each seam's latest message.
  const seamsSection = sectionNamed(drawer, 'Seams');
  const projectRows = seamsSection.children.slice(1);
  assert.equal(projectRows.length, fixture.seams.length);
  assert.match(text(projectRows[0]), /repeat Current repeat/);
  assert.ok(text(projectRows[0].children[0]), 'latest message timestamp is rendered');

  // View all is a completed-only, newest-first semantic list.
  evaluate('closeDrawer(false)');
  const liveLane = byClass(nodeFor('#board'), 'lane')[0];
  const liveViewAll = byClass(liveLane, 'completed-more')[0];
  await click(liveViewAll);
  assert.equal(evaluate('drawerState.view'), 'completed');
  assert.equal(text(byClass(drawer, 'drawer-title')[0]), 'Completed seams');
  const list = byClass(drawer, 'completed-list')[0];
  assert.equal(list.tag, 'ol');
  const listRows = byClass(list, 'completed-row');
  assert.equal(listRows.length, 6);
  assert.deepEqual(
    listRows.map(row => text(byClass(row, 'completed-row-title')[0])),
    [
      'Current repeat',
      'Done by stage',
      'Research result',
      'Archived repeat',
      'Superseded work',
      'Older archived repeat',
    ],
  );
  const historySessions = sectionNamed(drawer, 'Completed sessions');
  assert.equal(byClass(historySessions, 'completed-session').length, 2);
  assert.match(text(byClass(historySessions, 'completed-session')[0]), /Released July session/);
  assert.doesNotMatch(text(list), /Active seam|Archived non-terminal|current reused event/);
  assert.equal(sectionNamed(drawer, 'Git worktree'), undefined);
  assert.equal(sectionNamed(drawer, 'Project recent events'), undefined);

  // List → archived seam → list retains scroll/focus/current row and archived
  // details expose stored fields/paths only, never current events or artifacts.
  const archivedRow = listRows.find(row => text(row).includes('Archived repeat'));
  list.scrollTop = 37;
  await click(archivedRow);
  assert.equal(evaluate('drawerState.view'), 'seam');
  assert.equal(evaluate('drawerState.returnView'), 'completed');
  assert.equal(text(drawer.children[0]), '← Back to completed seams');
  assert.equal(sectionNamed(drawer, 'Seam artifacts'), undefined);
  assert.equal(sectionNamed(drawer, 'Seam verifications'), undefined);
  assert.equal(sectionNamed(drawer, 'Seam events'), undefined);
  assert.match(text(drawer), /Last activity/);
  assert.match(text(drawer), /archive\/repeat-plan\.md/);
  assert.doesNotMatch(text(drawer), /current reused event|Git worktree|Project recent events/);
  await click(drawer.children[0]);
  const restoredList = byClass(drawer, 'completed-list')[0];
  const selectedRow = byClass(restoredList, 'completed-row').find(
    row => row.attributes['aria-current'] === 'true',
  );
  assert.match(text(selectedRow), /Archived repeat/);
  assert.equal(restoredList.scrollTop, 37);
  assert.equal(documentMock.activeElement, selectedRow);
  assert.equal(
    byClass(restoredList, 'completed-row').filter(row => row.attributes['aria-current']).length,
    1,
  );

  // Current seam details preserve artifacts, verification output, events, and
  // artifact → seam → completed-list navigation state.
  const currentCompletedRow = byClass(restoredList, 'completed-row').find(row =>
    text(row).includes('Current repeat'),
  );
  restoredList.scrollTop = 51;
  await click(currentCompletedRow);
  const artifactSection = sectionNamed(drawer, 'Seam artifacts');
  assert.ok(artifactSection);
  assert.ok(sectionNamed(drawer, 'Seam verifications'));
  assert.ok(sectionNamed(drawer, 'Seam events'));
  const artifactButton = byClass(artifactSection, 'artifact-link')[0];
  await click(artifactButton);
  await flush();
  assert.equal(evaluate('drawerState.view'), 'artifact');
  assert.equal(evaluate('drawerState.returnView'), 'completed');
  assert.ok(nodeFor('#drawer').classList.contains('artifact-open'));
  assert.equal(text(byClass(drawer, 'artifact-content')[0]), '# Full seam plan\n');
  await click(byClass(drawer, 'artifact-back')[0]);
  assert.equal(evaluate('drawerState.view'), 'seam');
  assert.equal(evaluate('drawerState.returnView'), 'completed');
  assert.equal(text(drawer.children[0]), '← Back to completed seams');
  await click(drawer.children[0]);
  assert.equal(byClass(drawer, 'completed-list')[0].scrollTop, 51);

  // A completed card opened from the board returns to project context and
  // offers the explicit completed-list action when history has multiple rows.
  evaluate('closeDrawer(false)');
  const newestCard = byClass(byClass(nodeFor('#board'), 'lane')[0], 'completed-card')[0];
  await click(newestCard);
  assert.equal(evaluate('drawerState.returnView'), 'project');
  assert.equal(text(drawer.children[0]), '← Back to project details');
  assert.equal(text(byClass(drawer, 'view-completed')[0]), 'View completed seams');

  // Normal active seam drawer behavior, artifacts, and verification controls
  // remain intact.
  evaluate('closeDrawer(false)');
  const activeCard = byClass(byClass(nodeFor('#board'), 'lane')[0], 'workflow-card')[0];
  await click(activeCard);
  assert.equal(text(drawer.children[0]), '← Back to project details');
  assert.ok(sectionNamed(drawer, 'Seam artifacts'));
  const verificationSection = sectionNamed(drawer, 'Seam verifications');
  assert.ok(verificationSection);
  assert.match(text(verificationSection), /passed/);
  assert.match(text(verificationSection), /ok/);
  assert.ok(sectionNamed(drawer, 'Project recent events'));

  // Reload preserves the artifact selection by stable session+seam key, board
  // horizontal position, mobile carousel position, drawer position, focus, and
  // persisted collapse state.
  evaluate('closeDrawer(false)');
  const laneBeforeReload = byClass(nodeFor('#board'), 'lane')[0];
  const carouselBeforeReload = byClass(laneBeforeReload, 'workflow-carousel')[0];
  const scrollerBeforeReload = byClass(nodeFor('#board'), 'board-scroll')[0];
  scrollerBeforeReload.scrollLeft = 123;
  carouselBeforeReload.scrollLeft = 77;
  carouselBeforeReload.listeners.scroll();
  const allBeforeReload = byClass(laneBeforeReload, 'completed-more')[0];
  await click(allBeforeReload);
  const reloadList = byClass(drawer, 'completed-list')[0];
  reloadList.scrollTop = 29;
  const reloadCurrentRow = byClass(reloadList, 'completed-row').find(row =>
    text(row).includes('Current repeat'),
  );
  await click(reloadCurrentRow);
  await click(byClass(sectionNamed(drawer, 'Seam artifacts'), 'artifact-link')[0]);
  await flush();
  const artifactBeforeReload = byClass(drawer, 'artifact-content')[0];
  artifactBeforeReload.scrollTop = 211;
  artifactBeforeReload.listeners.scroll();
  nodeFor('#drawer').scrollTop = 18;
  documentMock.activeElement = nodeFor('#drawer-close');
  apiProjects = { '/repo': clone(fixture) };
  await eventSources[0].listeners.reload();
  await flush();
  assert.equal(evaluate('drawerState.view'), 'artifact');
  assert.equal(evaluate('drawerState.returnView'), 'completed');
  assert.equal(byClass(nodeFor('#board'), 'board-scroll')[0].scrollLeft, 123);
  assert.equal(byClass(byClass(nodeFor('#board'), 'lane')[0], 'workflow-carousel')[0].scrollLeft, 77);
  assert.equal(nodeFor('#drawer').scrollTop, 18);
  const artifactAfterReload = byClass(drawer, 'artifact-content')[0];
  assert.notEqual(artifactAfterReload, artifactBeforeReload);
  assert.equal(artifactAfterReload.scrollTop, 211);
  assert.equal(documentMock.activeElement, nodeFor('#drawer-close'));

  // A terminal current session can move to completed_sessions without changing
  // the selected seam key. Artifact view safely falls back to archived seam
  // details because archived artifacts are intentionally unavailable.
  const migrated = clone(fixture);
  const migratedSeam = migrated.seams.find(item => item.id === 'repeat');
  migrated.seams = migrated.seams.filter(item => item.id !== 'repeat');
  migrated.session_started = '2026-09-01T00:00:00Z';
  migrated.completed_sessions.push(
    completedSession({
      started: fixture.session_started,
      completed: '2026-08-31T00:00:00Z',
      seams: [migratedSeam],
      summary: { summary: 'Migrated current session' },
    }),
  );
  apiProjects = { '/repo': migrated };
  await evaluate('load()');
  assert.equal(evaluate('drawerState.view'), 'seam');
  assert.equal(evaluate('resolveSeamEntry(projects[drawerState.projectId], drawerState.seamKey).source'), 'archived');
  assert.match(text(byClass(drawer, 'drawer-notice')[0]), /artifact is no longer available/i);
  assert.equal(sectionNamed(drawer, 'Seam artifacts'), undefined);

  // Removing one repeated ID never substitutes the other session's seam. A
  // completed-return selection falls back to the completed list with notice.
  evaluate('closeDrawer(false)');
  apiProjects = { '/repo': clone(fixture) };
  await evaluate('load()');
  await click(byClass(byClass(nodeFor('#board'), 'lane')[0], 'completed-more')[0]);
  const fallbackList = byClass(drawer, 'completed-list')[0];
  const fallbackArchived = byClass(fallbackList, 'completed-row').find(row =>
    text(row).includes('Archived repeat'),
  );
  await click(fallbackArchived);
  const withoutArchivedRepeat = clone(fixture);
  withoutArchivedRepeat.completed_sessions[0].seams =
    withoutArchivedRepeat.completed_sessions[0].seams.filter(item => item.id !== 'repeat');
  apiProjects = { '/repo': withoutArchivedRepeat };
  await evaluate('load()');
  assert.equal(evaluate('drawerState.view'), 'completed');
  assert.equal(evaluate('drawerState.seamKey'), null);
  assert.match(text(byClass(drawer, 'drawer-notice')[0]), /selected seam is no longer available/i);
  assert.equal(byClass(drawer, 'completed-list').length, 1);

  // If a reload replaces the board card that opened the drawer, closing uses a
  // connected project control instead of trying to focus the detached card.
  evaluate('closeDrawer(false)');
  apiProjects = { '/repo': clone(fixture) };
  await evaluate('load()');
  const replacedOrigin = byClass(byClass(nodeFor('#board'), 'lane')[0], 'completed-card')[0];
  await click(replacedOrigin);
  const withNewerCompletion = clone(fixture);
  withNewerCompletion.seams.push(
    seam({
      id: 'newest-after-reload',
      title: 'Newest after reload',
      stage: 'done',
      state: 'shipped',
      display_status: 'shipped',
      first_seen: '2026-08-13T00:00:00Z',
      last_activity: '2026-08-14T00:00:00Z',
    }),
  );
  withNewerCompletion.last_activity = '2026-08-14T00:00:00Z';
  apiProjects = { '/repo': withNewerCompletion };
  await eventSources[0].listeners.reload();
  assert.equal(documentMock.contains(replacedOrigin), false);
  evaluate('closeDrawer()');
  assert.equal(documentMock.activeElement.dataset.focusKey, 'lane:/repo:coordinator');
  assert.equal(documentMock.contains(documentMock.activeElement), true);

  // If the project disappears, the open drawer closes, becomes inert, and does
  // not retain an invalid selection.
  await click(byClass(byClass(nodeFor('#board'), 'lane')[0], 'coordinator-card')[0]);
  apiProjects = {};
  await evaluate('load()');
  assert.equal(evaluate('drawerState'), null);
  assert.equal(nodeFor('#drawer').attributes['aria-hidden'], 'true');
  assert.equal(nodeFor('#drawer').attributes.inert, '');

  // Drawer accessibility: dynamic label, no modal/focus trap, Escape only acts
  // while open, and closing restores the invoking board control.
  apiProjects = { '/repo': clone(fixture) };
  await evaluate('load()');
  const accessibleCoordinator = byClass(byClass(nodeFor('#board'), 'lane')[0], 'coordinator-card')[0];
  await click(accessibleCoordinator);
  assert.equal(documentMock.activeElement.dataset.focusKey, 'drawer:heading');
  assert.equal(nodeFor('#drawer').attributes['aria-hidden'], 'false');
  assert.equal(nodeFor('#drawer').attributes['aria-labelledby'], 'drawer-heading');
  assert.equal(nodeFor('#drawer').attributes['aria-label'], undefined);
  documentListeners.keydown({ key: 'Escape' });
  assert.equal(nodeFor('#drawer').attributes['aria-hidden'], 'true');
  assert.equal(nodeFor('#drawer').attributes['aria-labelledby'], undefined);
  assert.equal(nodeFor('#drawer').attributes['aria-label'], 'Details');
  assert.equal(documentMock.activeElement.dataset.focusKey, 'lane:/repo:coordinator');
  documentListeners.keydown({ key: 'Escape' });
  assert.equal(nodeFor('#drawer').attributes['aria-hidden'], 'true');

  // HTML/CSS contracts cover dedicated announcements, inert drawer state,
  // shared seven-track desktop alignment, sticky Coordinator, mobile carousel,
  // focus visibility, target sizes, and reduced motion.
  assert.doesNotMatch(html, /id="board"[^>]*aria-live/);
  assert.match(html, /id="status"[^>]*role="status"[^>]*aria-live="polite"/);
  assert.match(html, /<aside id="drawer"[^>]*aria-label="Details"[^>]*aria-hidden="true"[^>]*inert/);
  assert.doesNotMatch(html, /scrim|aria-modal|role="dialog"/);
  assert.doesNotMatch(script, /scrim/);
  assert.match(css, /--board-tracks:\s*minmax\(216px,\s*0\.9fr\)\s*repeat\(6,\s*minmax\(180px,\s*1fr\)\)/);
  assert.match(css, /\.column-labels,\s*\.lane-grid\s*{[^}]*grid-template-columns:\s*var\(--board-tracks\)[^}]*min-width:\s*1296px/s);
  assert.match(css, /\.coordinator-label,\s*\.coordinator-column\s*{[^}]*position:\s*sticky[^}]*left:\s*0/s);
  const mobileCss = css.slice(
    css.indexOf('@media (max-width: 700px)'),
    css.indexOf('@media (prefers-reduced-motion: reduce)'),
  );
  assert.match(mobileCss, /\.workflow-carousel\s*{[^}]*scroll-snap-type:\s*x mandatory/s);
  assert.match(mobileCss, /\.column\s*{[^}]*min-width:\s*82vw/s);
  assert.match(mobileCss, /\.detail-grid\s*{[^}]*grid-template-columns:\s*minmax\(0,\s*1fr\)/s);
  assert.match(css, /\.detail-grid\s*{[^}]*repeat\(2,\s*minmax\(0,\s*1fr\)\)/s);
  assert.match(css, /\.detail-cell\s*{[^}]*min-width:\s*0[^}]*overflow-wrap:\s*anywhere/s);
  assert.match(css, /button:focus-visible/);
  assert.match(css, /min-height:\s*44px/);
  assert.match(css, /@media \(prefers-reduced-motion:\s*reduce\)/);
  assert.doesNotMatch(css, /\.column:before|\.column::before/);

  assert.equal(eventSources[0].url, '/api/events');
  assert.equal(eventSources[0].listeners.reload.name, 'load');
  assert.match(script, /new EventSource\("\/api\/events"\)/);
  assert.match(script, /source\.addEventListener\("reload", load\)/);

  console.log('web UI behavior: PASS');
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
