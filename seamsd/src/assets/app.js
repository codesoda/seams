const board = document.querySelector("#board");
const summary = document.querySelector("#summary");
const statusRegion = document.querySelector("#status");
const drawer = document.querySelector("#drawer");
const drawerContent = document.querySelector("#drawer-content");
const drawerClose = document.querySelector("#drawer-close");
const COLLAPSE_KEY = "seamsd.collapsed-projects.v1";
const COORDINATOR_COLUMN = "Coordinator";
let stageColumns = {};
let columns = [];
let projects = {};
let drawerState = null;
let drawerNotice = "";
let collapsedLanes = readCollapsedLanes();
let laneTickers = [];
let drawerTickers = [];
let boardScroller = null;
let completedListNode = null;
let artifactContentNode = null;
let boardScrollLeft = 0;
let drawerScrollTop = 0;
let lastCompletedCount = null;
let artifactRequest = 0;
const mobileLanePositions = {};
const mobileLaneTouched = new Set();

function readCollapsedLanes() {
  try {
    const value = JSON.parse(localStorage.getItem(COLLAPSE_KEY) || "{}");
    return value && typeof value === "object" && !Array.isArray(value)
      ? value
      : {};
  } catch (_) {
    return {};
  }
}

function laneCollapsed(project) {
  return Object.prototype.hasOwnProperty.call(collapsedLanes, project.id)
    ? collapsedLanes[project.id]
    : project.status === "cold";
}

function afterRender(callback) {
  if (typeof requestAnimationFrame === "function") {
    requestAnimationFrame(callback);
  } else {
    callback();
  }
}

function setLaneCollapsed(project, collapsed) {
  const retained = captureUiState();
  collapsedLanes[project.id] = collapsed;
  try {
    localStorage.setItem(COLLAPSE_KEY, JSON.stringify(collapsedLanes));
  } catch (_) {
    // Storage can be unavailable (private mode, quota). The lane state still
    // applies to this session; only persistence across reloads is lost.
  }
  render();
  refreshDrawerOrigin();
  restoreFocus(retained.focusKey);
}

const el = (tag, className, text) => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
};

const asArray = (value) => (Array.isArray(value) ? value : []);
const timestamp = (value) => {
  const result = new Date(value).getTime();
  return Number.isFinite(result) ? result : 0;
};
const displayDate = (value) =>
  value ? new Date(value).toLocaleString() : "Unknown";
const ago = (value) => {
  if (!value || !timestamp(value)) return "unknown";
  const seconds = Math.max(
    0,
    Math.floor((Date.now() - timestamp(value)) / 1000),
  );
  if (seconds < 60) return `${seconds}s ago`;
  if (seconds < 3600) return `${Math.floor(seconds / 60)}m ago`;
  if (seconds < 86400) return `${Math.floor(seconds / 3600)}h ago`;
  return `${Math.floor(seconds / 86400)}d ago`;
};
const elapsed = (value) => {
  if (!value || !timestamp(value)) return "—";
  const seconds = Math.max(
    0,
    Math.floor((Date.now() - timestamp(value)) / 1000),
  );
  if (seconds < 60) return `${seconds}s`;
  if (seconds < 3600) return `${Math.floor(seconds / 60)}m`;
  if (seconds < 86400) return `${Math.floor(seconds / 3600)}h`;
  return `${Math.floor(seconds / 86400)}d`;
};
const pad = (value) => String(value).padStart(2, "0");

// Clock-shaped duration for the running counters: MM:SS, then H:MM:SS, then
// Dd H:MM:SS. Seconds stay visible at every scale so a live badge is always
// visibly moving.
const duration = (from, to) => {
  const total = Math.max(
    0,
    Math.floor(
      ((to === null ? Date.now() : timestamp(to)) - timestamp(from)) / 1000,
    ),
  );
  const seconds = total % 60;
  const minutes = Math.floor(total / 60) % 60;
  const hours = Math.floor(total / 3600) % 24;
  const days = Math.floor(total / 86400);
  if (days) return `${days}d ${hours}:${pad(minutes)}:${pad(seconds)}`;
  if (hours) return `${hours}:${pad(minutes)}:${pad(seconds)}`;
  return `${pad(minutes)}:${pad(seconds)}`;
};

const SEAM_FINISHED = new Set(["shipped", "research_done", "superseded"]);
const seamFinished = (seam) =>
  seam.stage === "done" || SEAM_FINISHED.has(seam.state);

function makeSeamKey(sessionStarted, seamId) {
  return JSON.stringify([sessionStarted, seamId]);
}

function collectSeamEntries(project) {
  const entries = asArray(project.seams).map((seam) => ({
    key: makeSeamKey(project.session_started, seam.id),
    seam,
    source: "current",
    sessionStarted: project.session_started,
    sessionCompleted: null,
  }));
  for (const session of asArray(project.completed_sessions)) {
    for (const seam of asArray(session.seams)) {
      entries.push({
        key: makeSeamKey(session.started, seam.id),
        seam,
        source: "archived",
        sessionStarted: session.started,
        sessionCompleted: session.completed || null,
      });
    }
  }
  return entries;
}

function compareCompleted(left, right) {
  return (
    timestamp(right.seam.last_activity) - timestamp(left.seam.last_activity) ||
    timestamp(right.sessionStarted) - timestamp(left.sessionStarted) ||
    String(left.seam.id).localeCompare(String(right.seam.id)) ||
    left.key.localeCompare(right.key)
  );
}

function completedEntries(project) {
  return collectSeamEntries(project)
    .filter((entry) => seamFinished(entry.seam))
    .sort(compareCompleted);
}

function resolveSeamEntry(project, key) {
  if (!project || !key) return null;
  return collectSeamEntries(project).find((entry) => entry.key === key) || null;
}

function currentEntry(project, seam) {
  if (!seam) return null;
  const current = asArray(project.seams).find((item) => item.id === seam.id);
  if (!current) return null;
  return {
    key: makeSeamKey(project.session_started, current.id),
    seam: current,
    source: "current",
    sessionStarted: project.session_started,
    sessionCompleted: null,
  };
}

function currentSeamEntry(project) {
  return currentEntry(project, project.current_seam);
}

function workflowColumns() {
  const done = doneColumn();
  return columns.filter((column) => column !== done);
}

function doneColumn() {
  return (
    columns.find((column) => column.toLowerCase() === "done") ||
    columns.at(-1) ||
    "Done"
  );
}

// Live counters are re-timed every second without a full re-render, so drawer
// scroll position and artifact viewers survive the tick. Lane nodes are
// discarded by render(); drawer nodes by the next drawer render.
function runtimeNode(seam, className) {
  if (!seam.first_seen) {
    const unknown = el("span", className, "--:--");
    unknown.setAttribute(
      "title",
      "Started before this daemon recorded seam start times.",
    );
    return unknown;
  }
  const finished = seamFinished(seam);
  const until = finished ? seam.last_activity : null;
  const node = el("span", className, duration(seam.first_seen, until));
  node.setAttribute(
    "title",
    `${finished ? "Ran" : "Running"} since ${displayDate(seam.first_seen)}`,
  );
  if (!finished) node.dataset.runtimeSince = seam.first_seen;
  return node;
}

function tick() {
  for (const node of [...laneTickers, ...drawerTickers]) {
    node.textContent = duration(node.dataset.runtimeSince, null);
  }
}

function walk(root, visit) {
  if (!root) return null;
  if (visit(root)) return root;
  for (const child of root.children || []) {
    const result = walk(child, visit);
    if (result) return result;
  }
  return null;
}

function findFocusControl(key) {
  if (!key) return null;
  return (
    walk(drawer, (node) => node.dataset?.focusKey === key) ||
    walk(board, (node) => node.dataset?.focusKey === key)
  );
}

function restoreFocus(key) {
  const control = findFocusControl(key);
  if (control?.focus) afterRender(() => control.focus());
}

function captureUiState() {
  if (boardScroller) boardScrollLeft = boardScroller.scrollLeft || 0;
  if (drawerState) {
    drawerScrollTop = drawer.scrollTop || 0;
    if (completedListNode) {
      drawerState.completedScrollTop = completedListNode.scrollTop || 0;
    }
    if (artifactContentNode) {
      drawerState.artifactScrollTop = artifactContentNode.scrollTop || 0;
    }
  }
  return { focusKey: document.activeElement?.dataset?.focusKey || null };
}

function fallbackBoardControl(projectId) {
  return (
    findFocusControl(`lane:${projectId}:coordinator`) ||
    findFocusControl(`lane:${projectId}:project`) ||
    findFocusControl(`lane:${projectId}:toggle`)
  );
}

function refreshDrawerOrigin() {
  if (!drawerState) return;
  const key = drawerState.origin?.dataset?.focusKey;
  drawerState.origin =
    (key ? findFocusControl(key) : null) ||
    fallbackBoardControl(drawerState.projectId) ||
    null;
}

function completedTotal(snapshot) {
  return Object.values(snapshot).reduce(
    (total, project) => total + completedEntries(project).length,
    0,
  );
}

function announceCompletionChange(nextCount) {
  if (lastCompletedCount !== null && nextCount > lastCompletedCount) {
    const added = nextCount - lastCompletedCount;
    statusRegion.textContent = `${added} new completed seam${added === 1 ? "" : "s"}`;
  }
  lastCompletedCount = nextCount;
}

async function load() {
  const retained = captureUiState();
  try {
    const [projectResponse, stageResponse] = await Promise.all([
      fetch("/api/projects"),
      fetch("/api/stages"),
    ]);
    if (!projectResponse.ok || !stageResponse.ok) {
      throw new Error("request failed");
    }
    const snapshot = await projectResponse.json();
    const table = await stageResponse.json();
    projects = snapshot.projects || {};
    columns = table.columns || [];
    stageColumns = Object.fromEntries(
      asArray(table.stages).map((item) => [item.stage, item.column]),
    );
    announceCompletionChange(completedTotal(projects));
    render();
    refreshDrawerOrigin();
    if (drawerState) {
      reconcileDrawerState();
      if (drawerState)
        renderDrawer({ focusHeading: false, restoreScroll: true });
    }
    restoreFocus(retained.focusKey);
  } catch (error) {
    board.replaceChildren(
      el("div", "empty", `Unable to load daemon: ${error.message}`),
    );
    statusRegion.textContent = "Unable to refresh the SEAMS board";
  }
}

function render() {
  if (boardScroller) boardScrollLeft = boardScroller.scrollLeft || 0;
  board.replaceChildren();
  laneTickers = [];
  const values = Object.values(projects).sort(
    (a, b) => timestamp(b.last_activity) - timestamp(a.last_activity),
  );
  const collapsed = values.filter(laneCollapsed).length;
  summary.textContent = `${values.length} project lane${values.length === 1 ? "" : "s"} · ${values.filter((project) => project.pulse).length} active now · ${collapsed} collapsed`;
  if (!values.length) {
    boardScroller = null;
    board.append(
      el(
        "div",
        "empty",
        "No projects yet. A lane appears after the first publish.",
      ),
    );
    return;
  }

  boardScroller = el("div", "board-scroll");
  const labels = el("div", "column-labels");
  const coordinatorLabel = el("div", "column-label coordinator-label");
  coordinatorLabel.textContent = COORDINATOR_COLUMN;
  labels.append(coordinatorLabel);
  for (const column of columns) {
    labels.append(el("div", "column-label", column));
  }
  boardScroller.append(labels);
  values.forEach((project, index) =>
    boardScroller.append(renderLane(project, index)),
  );
  board.append(boardScroller);
  boardScroller.scrollLeft = boardScrollLeft;
  boardScroller.addEventListener("scroll", () => {
    boardScrollLeft = boardScroller.scrollLeft;
  });
}

function setFocusKey(node, key) {
  node.dataset.focusKey = key;
  return node;
}

function renderLane(project, index) {
  const collapsed = laneCollapsed(project);
  const lane = el(
    "section",
    `lane ${project.status}${collapsed ? " collapsed" : ""}`,
  );
  lane.dataset.projectId = project.id;
  const head = el("div", "lane-head");
  const toggle = setFocusKey(
    el("button", "lane-toggle", collapsed ? "▸" : "▾"),
    `lane:${project.id}:toggle`,
  );
  const details = setFocusKey(
    el("button", "lane-project", project.name),
    `lane:${project.id}:project`,
  );
  const bodyId = `lane-body-${index}`;
  toggle.type = "button";
  toggle.setAttribute("aria-expanded", String(!collapsed));
  if (!collapsed) toggle.setAttribute("aria-controls", bodyId);
  toggle.setAttribute(
    "aria-label",
    `${collapsed ? "Expand" : "Collapse"} ${project.name}`,
  );
  toggle.addEventListener("click", () => setLaneCollapsed(project, !collapsed));
  details.type = "button";
  details.setAttribute(
    "aria-label",
    `Open project and session details for ${project.name}`,
  );
  details.addEventListener("click", (event) =>
    openDrawer(project, null, event.currentTarget),
  );
  head.append(
    toggle,
    el("span", `pulse ${project.pulse ? "active" : ""}`),
    details,
    el("span", "badge", project.status),
    el("span", "path", project.worktree),
  );
  if (project.plan_title)
    head.append(el("span", "subject", project.plan_title));
  head.append(el("span", "last", ago(project.last_activity)));
  lane.append(head);

  if (collapsed) {
    lane.append(renderCompact(project));
    return lane;
  }

  const laneGrid = el("div", "lane-grid");
  laneGrid.id = bodyId;
  laneGrid.append(renderCoordinator(project, index));

  const carousel = el("div", "workflow-carousel");
  carousel.dataset.projectId = project.id;
  const cellByColumn = {};
  const realColumns = workflowColumns();
  const completed = completedEntries(project);
  for (const [columnIndex, columnName] of columns.entries()) {
    const headingId = `lane-${index}-column-${columnIndex}`;
    const cell = el("section", "column");
    cell.dataset.column = columnName;
    cell.setAttribute("aria-labelledby", headingId);
    const heading = el("h3", "column-heading", columnName);
    heading.id = headingId;
    cell.append(heading);
    cellByColumn[columnName] = cell;
    if (columnName === doneColumn()) {
      renderDoneCell(cell, project, completed);
    }
    carousel.append(cell);
  }

  const fallbackColumn = realColumns[0] || columns[0];
  if (masterPlanInProgress(project)) {
    const mapped = stageColumns[project.stage];
    const target = realColumns.includes(mapped) ? mapped : fallbackColumn;
    if (cellByColumn[target]) {
      cellByColumn[target].append(renderMasterPlanCard(project));
    }
  }
  for (const seam of asArray(project.seams).filter(
    (item) => !seamFinished(item),
  )) {
    const mapped = stageColumns[seam.stage];
    const target = realColumns.includes(mapped) ? mapped : fallbackColumn;
    if (cellByColumn[target]) {
      cellByColumn[target].append(
        renderCard(project, seam, currentEntry(project, seam)),
      );
    }
  }

  laneGrid.append(carousel);
  lane.append(laneGrid);
  restoreMobileCarousel(project, carousel, cellByColumn, fallbackColumn);
  return lane;
}

function restoreMobileCarousel(
  project,
  carousel,
  cellByColumn,
  fallbackColumn,
) {
  const current = currentSeamEntry(project);
  const mapped =
    current && seamFinished(current.seam)
      ? doneColumn()
      : stageColumns[current?.seam.stage || project.stage];
  const activeColumn = cellByColumn[mapped] || cellByColumn[fallbackColumn];
  const saved = mobileLanePositions[project.id];
  let restoring = true;
  afterRender(() => {
    if (mobileLaneTouched.has(project.id) && saved !== undefined) {
      carousel.scrollLeft = saved;
    } else if (activeColumn) {
      const activeIndex = [...carousel.children].indexOf(activeColumn);
      const measuredLeft = activeColumn.offsetLeft - carousel.offsetLeft;
      const estimatedLeft =
        activeIndex * ((carousel.clientWidth || 0) * 0.82 + 8);
      carousel.scrollLeft = Math.max(0, measuredLeft || estimatedLeft);
      mobileLanePositions[project.id] = carousel.scrollLeft;
    }
    afterRender(() => {
      restoring = false;
    });
  });
  carousel.addEventListener("scroll", () => {
    if (!restoring) mobileLaneTouched.add(project.id);
    mobileLanePositions[project.id] = carousel.scrollLeft;
  });
}

function renderCoordinator(project, index) {
  const cell = el("section", "coordinator-column");
  const headingId = `lane-${index}-coordinator`;
  cell.setAttribute("aria-labelledby", headingId);
  const heading = el("h3", "column-heading", COORDINATOR_COLUMN);
  heading.id = headingId;
  const card = setFocusKey(
    el("button", "coordinator-card"),
    `lane:${project.id}:coordinator`,
  );
  card.type = "button";
  card.setAttribute(
    "aria-label",
    `Open project and session details for ${project.name}`,
  );
  const icon = el("span", "coordinator-icon", "◇");
  icon.setAttribute("aria-hidden", "true");
  const role = el("span", "coordinator-role", COORDINATOR_COLUMN);
  const sessionTitle = el(
    "strong",
    "coordinator-session",
    project.plan_title || "Current session",
  );
  const current = project.current_seam;
  const sessionTime = el(
    "time",
    "coordinator-time",
    `Session started ${displayDate(project.session_started)}`,
  );
  if (project.session_started)
    sessionTime.setAttribute("datetime", project.session_started);
  const activity = project.pulse
    ? el("span", "coordinator-activity", "Project active now")
    : el(
        "time",
        "coordinator-activity",
        `Last project activity ${ago(project.last_activity)}`,
      );
  if (!project.pulse && project.last_activity) {
    activity.setAttribute("datetime", project.last_activity);
  }
  card.append(
    icon,
    role,
    sessionTitle,
    el("span", "coordinator-project", project.name),
    el(
      "span",
      "coordinator-current",
      current ? `Current: ${current.title || current.id}` : "No seam selected",
    ),
    el("span", "coordinator-state", `${project.stage} · ${project.status}`),
    sessionTime,
    activity,
  );
  card.addEventListener("click", (event) =>
    openDrawer(project, null, event.currentTarget),
  );
  cell.append(heading, card);
  return cell;
}

function renderDoneCell(cell, project, completed) {
  if (!completed.length) {
    cell.append(el("div", "done-empty", "No completed seams yet"));
    return;
  }
  cell.append(renderCompletedCard(project, completed[0]));
  if (completed.length > 1) {
    const more = completed.length - 1;
    const viewAll = setFocusKey(
      el("button", "completed-more", `${more} more completed · View all`),
      `lane:${project.id}:completed:all`,
    );
    viewAll.type = "button";
    viewAll.setAttribute(
      "aria-label",
      `View all ${completed.length} completed seams for ${project.name}`,
    );
    viewAll.addEventListener("click", (event) =>
      openCompleted(project, event.currentTarget),
    );
    cell.append(viewAll);
  }
}

function renderCompletedCard(project, entry) {
  const seam = entry.seam;
  const card = setFocusKey(
    el("button", "card completed-card"),
    `lane:${project.id}:completed:${entry.key}`,
  );
  card.type = "button";
  card.setAttribute(
    "aria-label",
    `Open completed seam ${seam.title || seam.id}, ${seam.id}, for ${project.name}`,
  );
  const completion = el(
    "time",
    "completed-time",
    `Completed ${displayDate(seam.last_activity)}`,
  );
  if (seam.last_activity)
    completion.setAttribute("datetime", seam.last_activity);
  const runtime = runtimeNode(seam, "completed-runtime");
  card.append(
    el("strong", "completed-title", seam.title || seam.id),
    el("span", "completed-id", `Seam ${seam.id}`),
    el(
      "span",
      "completed-status",
      seam.display_status || seam.state || seam.stage,
    ),
    runtime,
    completion,
  );
  card.addEventListener("click", (event) =>
    openSeam(project, entry, "project", event.currentTarget),
  );
  return card;
}

function renderCompact(project) {
  const compact = setFocusKey(
    el("button", "lane-compact"),
    `lane:${project.id}:compact`,
  );
  const current = project.current_seam;
  const latest = latestEvent(project);
  const tracked = currentSeamEntry(project)?.seam || null;
  const runtime = tracked
    ? runtimeNode(tracked, "compact-runtime")
    : el("span", "compact-runtime", "");
  if (runtime.dataset.runtimeSince) laneTickers.push(runtime);
  compact.type = "button";
  compact.setAttribute("aria-label", `Open ${project.name} details`);
  compact.append(
    el("span", "badge stage", project.stage),
    runtime,
    el(
      "span",
      "compact-seam",
      current
        ? current.title || current.id
        : `${asArray(project.seams).length} seam${asArray(project.seams).length === 1 ? "" : "s"}`,
    ),
    el("span", "compact-event", latest?.summary || "No recent event"),
  );
  if (project.git) {
    const git = el("span", "compact-git");
    git.append(
      document.createTextNode(`${asArray(project.git.files).length} files · `),
      el("span", "plus", `+${project.git.added}`),
      document.createTextNode(" "),
      el("span", "minus", `-${project.git.removed}`),
    );
    compact.append(git);
  }
  compact.addEventListener("click", (event) => {
    const entry = currentSeamEntry(project);
    if (entry) openSeam(project, entry, "project", event.currentTarget);
    else openDrawer(project, null, event.currentTarget);
  });
  return compact;
}

function masterPlanInProgress(project) {
  return (
    project.status !== "done" &&
    !project.current_seam &&
    !asArray(project.seams).some((seam) => !seamFinished(seam))
  );
}

function renderMasterPlanCard(project) {
  const card = setFocusKey(
    el("button", "card master-plan-card"),
    `lane:${project.id}:master-plan`,
  );
  card.type = "button";
  card.setAttribute(
    "aria-label",
    `Open master plan activity for ${project.name}`,
  );
  const title = el("span", "card-title");
  title.append(
    el("span", `pulse ${project.pulse ? "active" : ""}`),
    el("span", "", project.plan_title || "Master plan"),
  );
  const badges = el("span", "badges");
  badges.append(
    el("span", "badge", "master plan"),
    el("span", "badge stage", project.stage),
  );
  const agent = latestAgent(project);
  if (agent) badges.append(el("span", "badge", agent));
  if (project.review_rounds) {
    badges.append(
      el("span", "badge review", `review ${project.review_rounds}`),
    );
  }
  card.append(title, badges);
  const latest = latestEvent(project);
  if (latest) card.append(el("span", "event", latest.summary));
  card.addEventListener("click", (event) =>
    openDrawer(project, null, event.currentTarget),
  );
  return card;
}

function renderCard(project, seam, entry = currentEntry(project, seam)) {
  const card = setFocusKey(
    el("button", "card workflow-card"),
    `lane:${project.id}:seam:${entry?.key || seam.id}`,
  );
  card.type = "button";
  card.setAttribute(
    "aria-label",
    `Open seam ${seam.title || seam.id}, ${seam.id}, for ${project.name}`,
  );
  const title = el("span", "card-title");
  title.append(
    el(
      "span",
      `pulse ${project.pulse && seam.stage === project.stage ? "active" : ""}`,
    ),
    el("span", "", seam.title || seam.id),
  );
  card.append(title);
  const badges = el("span", "badges");
  badges.append(el("span", "badge stage", seam.stage));
  if (
    project.current_seam &&
    project.current_seam.id === seam.id &&
    latestAgent(project)
  ) {
    badges.append(el("span", "badge", latestAgent(project)));
  }
  if (project.review_rounds) {
    badges.append(
      el("span", "badge review", `review ${project.review_rounds}`),
    );
  }
  const runtime = runtimeNode(seam, "badge runtime");
  if (runtime.dataset.runtimeSince) laneTickers.push(runtime);
  badges.append(runtime);
  card.append(badges);
  const latest = latestEvent(project);
  if (latest) card.append(el("span", "event", latest.summary));
  if (project.git) {
    const git = el("span", "git");
    git.append(
      document.createTextNode(`${asArray(project.git.files).length} files · `),
      el("span", "plus", `+${project.git.added}`),
      document.createTextNode(" "),
      el("span", "minus", `-${project.git.removed}`),
    );
    card.append(git);
  }
  card.addEventListener("click", (event) => {
    event.stopPropagation?.();
    if (entry) openSeam(project, entry, "project", event.currentTarget);
  });
  return card;
}

function latestEvent(project) {
  const recentEvents = asArray(project.recent_events);
  const events = recentEvents.filter((event) => event.detail?.stale !== true);
  const candidates = events.length ? events : recentEvents;
  return candidates.reduce(
    (latest, event) =>
      !latest || timestamp(event.ts) > timestamp(latest.ts) ? event : latest,
    null,
  );
}

function latestAgent(project) {
  return (
    [...asArray(project.recent_events)].reverse().find((event) => event.agent)
      ?.agent || ""
  );
}

function seamLastMessage(project, seam) {
  return (
    asArray(project.recent_events)
      .filter((event) => event.seam === seam.id)
      .reduce(
        (latest, event) =>
          !latest || timestamp(event.ts) > timestamp(latest)
            ? event.ts
            : latest,
        null,
      ) || seam.last_activity
  );
}

function addSection(root, title) {
  const section = el("section", "drawer-section");
  section.append(el("h3", "", title));
  root.append(section);
  return section;
}

function detailGrid(fields) {
  const grid = el("div", "detail-grid");
  for (const [label, value] of fields) {
    const cell = el("div", "detail-cell");
    cell.append(
      el("b", "", label),
      value && typeof value === "object"
        ? value
        : document.createTextNode(value || "—"),
    );
    grid.append(cell);
  }
  return grid;
}

function eventsForSeam(project, seam) {
  return asArray(project.recent_events)
    .filter((event) => event.seam === seam.id)
    .sort((a, b) => timestamp(b.ts) - timestamp(a.ts));
}

function artifactsForSeam(project, seam) {
  const artifacts = new Map();
  const add = (label, path, kind) => {
    if (path && path !== "(none)" && !artifacts.has(path)) {
      artifacts.set(path, { label, path, kind });
    }
  };
  add("Seam plan", seam.plan, "plan");
  add("Seam report", seam.report, "report");
  for (const event of eventsForSeam(project, seam)) {
    const run = event.detail?.run_id || displayDate(event.ts);
    add(`Verification ${run}`, event.detail?.evidence, "verification");
    add("Recorded artifact", event.detail?.artifact, "record");
  }
  return [...artifacts.values()];
}

function appendTimeline(root, events, emptyText) {
  const timeline = el("ol", "timeline");
  if (!events.length) {
    root.append(el("div", "event", emptyText));
    return;
  }
  for (const event of events) {
    const item = el("li", "");
    const time = el("time", "", `${displayDate(event.ts)} · ${event.kind}`);
    if (event.ts) time.setAttribute("datetime", event.ts);
    item.append(time, document.createTextNode(event.summary));
    timeline.append(item);
  }
  root.append(timeline);
}

function drawerHeading(text, className) {
  const heading = el("h2", className, text);
  heading.id = "drawer-heading";
  heading.tabIndex = -1;
  heading.dataset.focusKey = "drawer:heading";
  return heading;
}

function appendNotice() {
  if (!drawerNotice) return;
  const notice = el("div", "drawer-notice", drawerNotice);
  notice.setAttribute("role", "status");
  drawerContent.append(notice);
  drawerNotice = "";
}

function appendSeamHeader(project, entry) {
  const { seam, source } = entry;
  const runtime = runtimeNode(seam, "detail-runtime");
  if (runtime.dataset.runtimeSince) drawerTickers.push(runtime);
  drawerContent.append(
    el(
      "div",
      "context-label",
      source === "archived" ? "Archived seam" : "Seam-specific",
    ),
    drawerHeading(seam.title || seam.id, "drawer-title"),
    el("div", "drawer-path", `Seam ${seam.id}`),
    detailGrid([
      ["Stage", seam.stage],
      ["Status", seam.display_status || seam.state || seam.stage],
      [seamFinished(seam) ? "Total runtime" : "Running for", runtime],
      ["Started", seam.first_seen ? displayDate(seam.first_seen) : ""],
      ["Kind", seam.kind],
      ["Tier", seam.tier],
      ["Checklist", seam.checklist],
      ["Commit", seam.commit],
      [
        source === "archived" ? "Last activity" : "Last message",
        displayDate(
          source === "archived"
            ? seam.last_activity
            : seamLastMessage(project, seam),
        ),
      ],
      ["Session started", displayDate(entry.sessionStarted)],
      ...(entry.sessionCompleted
        ? [["Session completed", displayDate(entry.sessionCompleted)]]
        : []),
    ]),
  );
}

function appendSeamArtifacts(project, entry) {
  const artifacts = artifactsForSeam(project, entry.seam);
  const artifactSection = addSection(drawerContent, "Seam artifacts");
  if (!artifacts.length) {
    artifactSection.append(
      el("div", "event", "No plan or report path published yet."),
    );
    return;
  }
  const list = el("div", "artifact-list");
  for (const artifact of artifacts) {
    const button = setFocusKey(
      el("button", "artifact-link"),
      `drawer:artifact:${artifact.path}`,
    );
    button.type = "button";
    button.append(
      el("span", "artifact-kind", artifact.kind),
      el("strong", "", artifact.label),
      el("span", "artifact-path", artifact.path),
      el("span", "artifact-open-icon", "Inspect →"),
    );
    button.addEventListener("click", () =>
      openArtifact(project, entry, artifact),
    );
    list.append(button);
  }
  artifactSection.append(list);
}

function verificationItem(verification) {
  const item = el("article", "verification");
  const result = verification.detail?.exit;
  const time = el(
    "time",
    "",
    `${displayDate(verification.ts)} · ${verification.detail?.run_id || "verification"}`,
  );
  if (verification.ts) time.setAttribute("datetime", verification.ts);
  item.append(
    time,
    el(
      "span",
      `badge ${Number(result) === 0 ? "verification-pass" : "verification-fail"}`,
      result === undefined
        ? "unknown"
        : Number(result) === 0
          ? "passed"
          : `exit ${result}`,
    ),
  );
  if (verification.detail?.duration_secs !== undefined) {
    item.append(
      el(
        "span",
        "verification-duration",
        `${verification.detail.duration_secs}s`,
      ),
    );
  }
  if (verification.detail?.output_tail) {
    item.append(
      el("pre", "verification-output", verification.detail.output_tail),
    );
  }
  return item;
}

function appendSeamVerifications(seamEvents) {
  const verifications = seamEvents.filter(
    (event) => event.detail?.event === "verify" || event.detail?.run_id,
  );
  const verificationSection = addSection(drawerContent, "Seam verifications");
  if (!verifications.length) {
    verificationSection.append(
      el("div", "event", "No verification runs published for this seam."),
    );
    return;
  }
  for (const verification of verifications) {
    verificationSection.append(verificationItem(verification));
  }
}

function appendArchivedPaths(seam) {
  const paths = [
    ["Plan", seam.plan],
    ["Report", seam.report],
  ].filter(([, path]) => path && path !== "(none)");
  if (!paths.length) return;
  const section = addSection(drawerContent, "Stored paths");
  for (const [label, path] of paths) {
    const row = el("div", "archived-path");
    row.append(el("b", "", label), el("span", "artifact-path", path));
    section.append(row);
  }
}

function renderSeamContext(project, entry) {
  appendSeamHeader(project, entry);
  if (entry.source === "archived") {
    appendArchivedPaths(entry.seam);
    return;
  }
  appendSeamArtifacts(project, entry);
  const seamEvents = eventsForSeam(project, entry.seam);
  appendSeamVerifications(seamEvents);
  const eventSection = addSection(drawerContent, "Seam events");
  appendTimeline(
    eventSection,
    seamEvents,
    "No seam-specific events published yet.",
  );
  drawerContent.append(el("div", "context-divider"));
}

function appendProjectHeader(project, primary = true) {
  const counters = project.counters || {};
  const heading = primary
    ? drawerHeading(project.name, "context-title")
    : el("h2", "context-title", project.name);
  drawerContent.append(
    el("div", "context-label", "Project / worktree"),
    heading,
    ...(project.plan_title
      ? [el("div", "context-subject", project.plan_title)]
      : []),
    el("div", "drawer-path", project.project_root),
    detailGrid([
      ["Project stage", project.stage],
      ["Column", project.column],
      ["Status", project.status],
      ["Latest agent", latestAgent(project)],
      ["Session started", displayDate(project.session_started)],
      ["Stage time", elapsed(project.stage_started)],
      ["Current events", String(counters.events ?? 0)],
      ["Current verifications", String(counters.verifies ?? 0)],
      ["Current records", String(counters.records ?? 0)],
      ["Current terminal", String(counters.terminal ?? 0)],
      ["Worktree", project.worktree],
      ["SEAMS", project.seams_version],
    ]),
  );
}

function appendProjectSeams(project, selectedEntry = null) {
  const seamSection = addSection(
    drawerContent,
    selectedEntry ? "Project seams" : "Seams",
  );
  if (asArray(project.seams).length) {
    const ordered = [...project.seams].sort(
      (a, b) =>
        timestamp(seamLastMessage(project, b)) -
        timestamp(seamLastMessage(project, a)),
    );
    for (const item of ordered) {
      const entry = currentEntry(project, item);
      const row = setFocusKey(
        el(
          "button",
          `file seam-row${selectedEntry?.key === entry.key ? " selected" : ""}`,
        ),
        `drawer:project-seam:${entry.key}`,
      );
      const itemTimestamp = seamLastMessage(project, item);
      row.type = "button";
      const time = el("time", "seam-time", displayDate(itemTimestamp));
      if (itemTimestamp) time.setAttribute("datetime", itemTimestamp);
      row.append(
        time,
        el("span", "", `${item.id} ${item.title || ""}`.trim()),
        el("span", "badge stage", item.stage),
      );
      row.addEventListener("click", () =>
        openSeam(project, entry, "project", drawerState?.origin || null),
      );
      seamSection.append(row);
    }
  } else {
    seamSection.append(el("div", "event", "No seam snapshots published yet."));
  }
}

function appendGitWorktree(project) {
  if (!project.git) return;
  const gitSection = addSection(drawerContent, "Git worktree");
  const branch = el(
    "div",
    "event",
    `${project.git.branch || "detached"}${project.git.upstream ? ` → ${project.git.upstream}` : ""} · ahead ${project.git.ahead} / behind ${project.git.behind}`,
  );
  gitSection.append(branch);
  for (const file of asArray(project.git.files)) {
    const row = el("div", "file");
    const flags = [
      file.staged && "staged",
      file.unstaged && "unstaged",
      file.untracked && "new",
    ]
      .filter(Boolean)
      .join(", ");
    row.append(
      el("span", "", file.path),
      el("span", "", `${flags} +${file.added} -${file.removed}`),
    );
    gitSection.append(row);
  }
}

function appendProjectEvents(project) {
  const eventsSection = addSection(drawerContent, "Project recent events");
  appendTimeline(
    eventsSection,
    [...asArray(project.recent_events)].sort(
      (a, b) => timestamp(b.ts) - timestamp(a.ts),
    ),
    "No project events published yet.",
  );
  const latestDetail = [...asArray(project.recent_events)]
    .reverse()
    .find((event) => event.detail && Object.keys(event.detail).length);
  if (latestDetail) {
    const detailSection = addSection(
      drawerContent,
      "Latest project event detail",
    );
    detailSection.append(
      el("pre", "summary-json", JSON.stringify(latestDetail.detail, null, 2)),
    );
  }
}

function orderedCompletedSessions(project) {
  return [...asArray(project.completed_sessions)].sort(
    (a, b) =>
      timestamp(b.completed) - timestamp(a.completed) ||
      timestamp(b.started) - timestamp(a.started),
  );
}

function appendCompletedSessions(project) {
  const sessions = orderedCompletedSessions(project);
  if (!sessions.length) return;
  const section = addSection(drawerContent, "Completed sessions");
  const list = el("ol", "completed-session-list");
  for (const session of sessions) {
    const counters = session.counters || {};
    const item = el("li", "completed-session");
    item.append(
      el(
        "h4",
        "completed-session-title",
        `Completed ${displayDate(session.completed)}`,
      ),
      detailGrid([
        ["Started", displayDate(session.started)],
        ["Completed", displayDate(session.completed)],
        ["Final stage", session.final_stage],
        ["Seams", String(asArray(session.seams).length)],
        ["Events", String(counters.events ?? 0)],
        ["Verifications", String(counters.verifies ?? 0)],
        ["Records", String(counters.records ?? 0)],
        ["Terminal", String(counters.terminal ?? 0)],
      ]),
      el("b", "completed-session-summary-label", "Session summary"),
      el(
        "pre",
        "summary-json completed-session-summary",
        JSON.stringify(session.summary ?? {}, null, 2),
      ),
    );
    list.append(item);
  }
  section.append(list);
}

function renderProjectView(project) {
  appendNotice();
  appendProjectHeader(project, true);
  appendProjectSeams(project);
  appendGitWorktree(project);
  appendProjectEvents(project);
  appendCompletedSessions(project);
}

function renderCompletedView(project) {
  const completed = completedEntries(project);
  appendNotice();
  drawerContent.append(
    el("div", "context-label", "Project history"),
    drawerHeading("Completed seams", "drawer-title"),
    el(
      "div",
      "drawer-path",
      `${project.name} · ${completed.length} completed seam${completed.length === 1 ? "" : "s"}`,
    ),
  );
  completedListNode = el("ol", "completed-list");
  if (!completed.length) {
    const item = el("li", "completed-list-empty", "No completed seams yet");
    completedListNode.append(item);
  }
  for (const entry of completed) {
    const seam = entry.seam;
    const item = el("li", "completed-list-item");
    const row = setFocusKey(
      el("button", "completed-row"),
      `drawer:completed:${entry.key}`,
    );
    row.type = "button";
    row.setAttribute(
      "aria-label",
      `Open completed seam ${seam.title || seam.id}, ${seam.id}, for ${project.name}`,
    );
    if (drawerState.focusSeamKey === entry.key) {
      row.setAttribute("aria-current", "true");
    }
    const completion = el(
      "time",
      "completed-row-time",
      `Completed ${displayDate(seam.last_activity)}`,
    );
    if (seam.last_activity)
      completion.setAttribute("datetime", seam.last_activity);
    const session = el(
      "time",
      "completed-row-session",
      `Session started ${displayDate(entry.sessionStarted)}`,
    );
    if (entry.sessionStarted)
      session.setAttribute("datetime", entry.sessionStarted);
    row.append(
      el("strong", "completed-row-title", seam.title || seam.id),
      el("span", "completed-row-id", `Seam ${seam.id}`),
      el(
        "span",
        "completed-row-status",
        seam.display_status || seam.state || seam.stage,
      ),
      completion,
      session,
    );
    row.addEventListener("click", () => {
      drawerState.completedScrollTop = completedListNode.scrollTop || 0;
      drawerState.focusSeamKey = entry.key;
      drawerState.view = "seam";
      drawerState.seamKey = entry.key;
      drawerState.artifact = null;
      drawerState.returnView = "completed";
      drawerScrollTop = 0;
      renderDrawer({ focusHeading: true });
    });
    item.append(row);
    completedListNode.append(item);
  }
  completedListNode.addEventListener("scroll", () => {
    if (drawerState?.view === "completed") {
      drawerState.completedScrollTop = completedListNode.scrollTop || 0;
    }
  });
  drawerContent.append(completedListNode);
  completedListNode.scrollTop = drawerState.completedScrollTop || 0;
  appendCompletedSessions(project);
}

function renderBackToCompleted() {
  const back = setFocusKey(
    el("button", "drawer-back", "← Back to completed seams"),
    "drawer:back-completed",
  );
  back.type = "button";
  back.addEventListener("click", () => {
    const focusKey = drawerState.seamKey;
    drawerState.view = "completed";
    drawerState.seamKey = null;
    drawerState.artifact = null;
    drawerState.returnView = null;
    drawerState.focusSeamKey = focusKey;
    drawerScrollTop = 0;
    renderDrawer({ focusHeading: false });
    restoreFocus(`drawer:completed:${focusKey}`);
  });
  drawerContent.append(back);
}

function renderBackToProject() {
  const back = setFocusKey(
    el("button", "drawer-back", "← Back to project details"),
    "drawer:back-project",
  );
  back.type = "button";
  back.addEventListener("click", () => {
    drawerState.view = "project";
    drawerState.seamKey = null;
    drawerState.artifact = null;
    drawerState.returnView = null;
    drawerScrollTop = 0;
    renderDrawer({ focusHeading: true });
  });
  drawerContent.append(back);
}

function appendViewCompletedAction(project) {
  const action = setFocusKey(
    el("button", "view-completed", "View completed seams"),
    "drawer:view-completed",
  );
  action.type = "button";
  action.setAttribute(
    "aria-label",
    `View all ${completedEntries(project).length} completed seams for ${project.name}`,
  );
  action.addEventListener("click", () => {
    drawerState.view = "completed";
    drawerState.seamKey = null;
    drawerState.artifact = null;
    drawerState.returnView = null;
    drawerState.focusSeamKey = null;
    drawerState.completedScrollTop = 0;
    drawerScrollTop = 0;
    renderDrawer({ focusHeading: true });
  });
  drawerContent.append(action);
}

function renderSeamView(project, entry) {
  appendNotice();
  if (drawerState.returnView === "completed") renderBackToCompleted();
  else if (drawerState.returnView === "project") renderBackToProject();
  renderSeamContext(project, entry);
  if (
    drawerState.returnView === "project" &&
    seamFinished(entry.seam) &&
    completedEntries(project).length > 1
  ) {
    appendViewCompletedAction(project);
  }
  if (entry.source === "current") {
    appendProjectHeader(project, false);
    appendProjectSeams(project, entry);
    appendGitWorktree(project);
    appendProjectEvents(project);
    appendCompletedSessions(project);
  }
}

function renderArtifactView(project, entry, artifact) {
  const viewer = el("section", "artifact-viewer");
  const back = setFocusKey(
    el("button", "artifact-back", "← Back to seam"),
    "drawer:back-seam",
  );
  back.type = "button";
  back.addEventListener("click", () => {
    drawerState.view = "seam";
    drawerState.artifact = null;
    drawerScrollTop = 0;
    renderDrawer({ focusHeading: true });
  });
  const content = el("pre", "artifact-content", "Loading…");
  artifactContentNode = content;
  content.addEventListener("scroll", () => {
    if (drawerState?.view === "artifact") {
      drawerState.artifactScrollTop = content.scrollTop || 0;
    }
  });
  viewer.append(
    back,
    el("div", "context-label", artifact.kind),
    drawerHeading(artifact.label, "drawer-title"),
    el("div", "drawer-path", artifact.path),
    content,
  );
  drawerContent.append(viewer);
  fetchArtifact(project, entry, artifact, viewer, content);
}

async function fetchArtifact(project, entry, artifact, viewer, content) {
  const request = ++artifactRequest;
  const query = new URLSearchParams({
    project: project.id,
    seam: entry.seam.id,
    path: artifact.path,
  });
  try {
    const response = await fetch(`/api/artifact?${query}`);
    if (!response.ok) throw new Error(await response.text());
    const payload = await response.json();
    if (
      request !== artifactRequest ||
      drawerState?.view !== "artifact" ||
      drawerState.seamKey !== entry.key ||
      drawerState.artifact?.path !== artifact.path
    ) {
      return;
    }
    content.textContent = payload.content;
    if (payload.truncated) {
      viewer.insertBefore(
        el("div", "artifact-warning", "File truncated at 2 MiB."),
        content,
      );
    }
    afterRender(() => {
      if (
        artifactContentNode === content &&
        drawerState?.view === "artifact" &&
        drawerState.seamKey === entry.key &&
        drawerState.artifact?.path === artifact.path
      ) {
        content.scrollTop = drawerState.artifactScrollTop || 0;
      }
    });
  } catch (error) {
    if (request === artifactRequest) {
      content.textContent = `Unable to load artifact: ${error.message}`;
    }
  }
}

function showDrawer() {
  drawer.classList.add("open");
  drawer.setAttribute("aria-hidden", "false");
  drawer.removeAttribute("inert");
}

function renderDrawer({ focusHeading = false, restoreScroll = false } = {}) {
  if (!drawerState) return;
  const project = projects[drawerState.projectId];
  if (!project) {
    closeDrawer(false);
    return;
  }
  drawerTickers = [];
  completedListNode = null;
  artifactContentNode = null;
  artifactRequest += 1;
  drawer.classList.remove("artifact-open");
  drawerContent.replaceChildren();
  let entry = null;
  if (drawerState.view === "seam" || drawerState.view === "artifact") {
    entry = resolveSeamEntry(project, drawerState.seamKey);
    if (!entry) {
      reconcileDrawerState();
      if (!drawerState) return;
      renderDrawer({ focusHeading, restoreScroll });
      return;
    }
  }

  if (drawerState.view === "project") renderProjectView(project);
  else if (drawerState.view === "completed") renderCompletedView(project);
  else if (drawerState.view === "seam") renderSeamView(project, entry);
  else if (drawerState.view === "artifact") {
    drawer.classList.add("artifact-open");
    renderArtifactView(project, entry, drawerState.artifact);
  }
  drawer.removeAttribute("aria-label");
  drawer.setAttribute("aria-labelledby", "drawer-heading");
  showDrawer();
  drawer.scrollTop = restoreScroll ? drawerScrollTop : 0;
  if (focusHeading) restoreFocus("drawer:heading");
}

function drawerBase(project, origin) {
  return {
    view: "project",
    projectId: project.id,
    seamKey: null,
    artifact: null,
    returnView: null,
    origin: origin || null,
    completedScrollTop: 0,
    artifactScrollTop: 0,
    focusSeamKey: null,
  };
}

function openDrawer(project, seam = null, origin = null) {
  if (seam) {
    const entry = currentEntry(project, seam);
    if (entry) {
      openSeam(project, entry, "project", origin);
      return;
    }
  }
  drawerState = drawerBase(project, origin);
  drawerNotice = "";
  drawerScrollTop = 0;
  renderDrawer({ focusHeading: true });
}

function openCompleted(project, origin = null) {
  drawerState = {
    ...drawerBase(project, origin),
    view: "completed",
  };
  drawerNotice = "";
  drawerScrollTop = 0;
  renderDrawer({ focusHeading: true });
}

function openSeam(project, entry, returnView = "project", origin = null) {
  const previous = drawerState?.projectId === project.id ? drawerState : null;
  drawerState = {
    ...drawerBase(project, origin || previous?.origin || null),
    view: "seam",
    seamKey: entry.key,
    returnView,
    completedScrollTop: previous?.completedScrollTop || 0,
    focusSeamKey:
      returnView === "completed" ? entry.key : previous?.focusSeamKey || null,
  };
  drawerNotice = "";
  drawerScrollTop = 0;
  renderDrawer({ focusHeading: true });
}

function openArtifact(project, entryOrSeam, artifact) {
  const entry = entryOrSeam.key
    ? entryOrSeam
    : currentEntry(project, entryOrSeam);
  if (!entry || entry.source !== "current") return;
  const previous = drawerState;
  drawerState = {
    ...drawerBase(project, previous?.origin || null),
    view: "artifact",
    seamKey: entry.key,
    artifact,
    returnView: previous?.returnView || "project",
    completedScrollTop: previous?.completedScrollTop || 0,
    focusSeamKey: previous?.focusSeamKey || null,
  };
  drawerScrollTop = 0;
  renderDrawer({ focusHeading: true });
}

function artifactStillValid(project, entry, artifact) {
  return (
    entry.source === "current" &&
    artifactsForSeam(project, entry.seam).some(
      (candidate) =>
        candidate.path === artifact?.path && candidate.kind === artifact?.kind,
    )
  );
}

function reconcileDrawerState() {
  if (!drawerState) return;
  const project = projects[drawerState.projectId];
  if (!project) {
    closeDrawer(false);
    return;
  }
  if (drawerState.view === "project" || drawerState.view === "completed")
    return;
  const entry = resolveSeamEntry(project, drawerState.seamKey);
  if (!entry) {
    const completedReturn = drawerState.returnView === "completed";
    drawerState.view = completedReturn ? "completed" : "project";
    drawerState.seamKey = null;
    drawerState.artifact = null;
    drawerState.returnView = null;
    drawerState.focusSeamKey = null;
    drawerNotice = completedReturn
      ? "The selected seam is no longer available. Returned to completed seams."
      : "The selected seam is no longer available. Returned to project details.";
    return;
  }
  if (
    drawerState.view === "artifact" &&
    !artifactStillValid(project, entry, drawerState.artifact)
  ) {
    drawerState.view = "seam";
    drawerState.artifact = null;
    drawerNotice =
      "The selected artifact is no longer available. Returned to seam details.";
  }
}

function closeDrawer(restoreOrigin = true) {
  if (!drawerState && drawer.getAttribute?.("aria-hidden") !== "false") return;
  const projectId = drawerState?.projectId || null;
  const originKey = drawerState?.origin?.dataset?.focusKey;
  drawerState = null;
  drawerNotice = "";
  drawerTickers = [];
  completedListNode = null;
  artifactContentNode = null;
  artifactRequest += 1;
  drawer.classList.remove("open", "artifact-open");
  drawer.setAttribute("aria-hidden", "true");
  drawer.setAttribute("inert", "");
  drawer.removeAttribute("aria-labelledby");
  drawer.setAttribute("aria-label", "Details");
  if (restoreOrigin) {
    const control =
      findFocusControl(originKey) || fallbackBoardControl(projectId);
    if (control?.focus) afterRender(() => control.focus());
  }
}

drawerClose.dataset.focusKey = "drawer:close";
drawerClose.addEventListener("click", () => closeDrawer());
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && drawerState) closeDrawer();
});

function connect() {
  const source = new EventSource("/api/events");
  const connection = document.querySelector(".connection");
  source.onopen = () => {
    connection.classList.add("live");
    document.querySelector("#connection-text").textContent = "live";
    statusRegion.textContent = "Live connection";
    load();
  };
  source.addEventListener("reload", load);
  source.onerror = () => {
    connection.classList.remove("live");
    document.querySelector("#connection-text").textContent = "reconnecting";
    statusRegion.textContent = "Connection lost; reconnecting";
  };
}

load();
connect();
setInterval(tick, 1000);
setInterval(() => {
  if (Object.keys(projects).length) {
    const retained = captureUiState();
    render();
    refreshDrawerOrigin();
    restoreFocus(retained.focusKey);
  }
}, 30000);
