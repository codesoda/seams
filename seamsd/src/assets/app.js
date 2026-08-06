const board = document.querySelector("#board");
const summary = document.querySelector("#summary");
const drawer = document.querySelector("#drawer");
const scrim = document.querySelector("#scrim");
const drawerContent = document.querySelector("#drawer-content");
const COLLAPSE_KEY = "seamsd.collapsed-projects.v1";
let stageColumns = {};
let columns = [];
let projects = {};
let selected = null;
let collapsedLanes = readCollapsedLanes();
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
function setLaneCollapsed(project, collapsed) {
  collapsedLanes[project.id] = collapsed;
  try {
    localStorage.setItem(COLLAPSE_KEY, JSON.stringify(collapsedLanes));
  } catch (_) {
    // Storage can be unavailable (private mode, quota). The lane state still
    // applies to this session; only persistence across reloads is lost.
  }
  render();
}
const el = (tag, className, text) => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
};
const ago = (value) => {
  const seconds = Math.max(
    0,
    Math.floor((Date.now() - new Date(value).getTime()) / 1000),
  );
  if (seconds < 60) return `${seconds}s ago`;
  if (seconds < 3600) return `${Math.floor(seconds / 60)}m ago`;
  if (seconds < 86400) return `${Math.floor(seconds / 3600)}h ago`;
  return `${Math.floor(seconds / 86400)}d ago`;
};
const elapsed = (value) => {
  const seconds = Math.max(
    0,
    Math.floor((Date.now() - new Date(value).getTime()) / 1000),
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
    Math.floor(((to === null ? Date.now() : new Date(to).getTime()) -
      new Date(from).getTime()) / 1000),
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
// Live counters are re-timed every second without a full re-render, so drawer
// scroll position and artifact viewers survive the tick. Lane nodes are
// discarded by render(); drawer nodes by the next drawer open.
let laneTickers = [];
let drawerTickers = [];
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
    `${finished ? "Ran" : "Running"} since ${new Date(seam.first_seen).toLocaleString()}`,
  );
  if (!finished) node.dataset.runtimeSince = seam.first_seen;
  return node;
}
function tick() {
  for (const node of [...laneTickers, ...drawerTickers]) {
    node.textContent = duration(node.dataset.runtimeSince, null);
  }
}
async function load() {
  try {
    const [projectResponse, stageResponse] = await Promise.all([
      fetch("/api/projects"),
      fetch("/api/stages"),
    ]);
    if (!projectResponse.ok || !stageResponse.ok)
      throw new Error("request failed");
    const snapshot = await projectResponse.json();
    const table = await stageResponse.json();
    projects = snapshot.projects;
    columns = table.columns;
    stageColumns = Object.fromEntries(
      table.stages.map((item) => [item.stage, item.column]),
    );
    render();
    if (selected) {
      const project = projects[selected.project];
      const seam = project?.seams.find((item) => item.id === selected.seam);
      if (project && seam && selected.artifact) {
        openArtifact(project, seam, selected.artifact);
      } else if (project) {
        openDrawer(project, seam);
      }
    }
  } catch (error) {
    board.replaceChildren(
      el("div", "empty", `Unable to load daemon: ${error.message}`),
    );
  }
}
function render() {
  board.replaceChildren();
  laneTickers = [];
  const values = Object.values(projects).sort(
    (a, b) => new Date(b.last_activity) - new Date(a.last_activity),
  );
  const collapsed = values.filter(laneCollapsed).length;
  summary.textContent = `${values.length} project lane${values.length === 1 ? "" : "s"} · ${values.filter((project) => project.pulse).length} active now · ${collapsed} collapsed`;
  if (!values.length) {
    board.append(
      el(
        "div",
        "empty",
        "No projects yet. A lane appears after the first publish.",
      ),
    );
    return;
  }
  const labels = el("div", "column-labels");
  for (const column of columns)
    labels.append(el("div", "column-label", column));
  board.append(labels);
  values.forEach((project, index) => board.append(renderLane(project, index)));
}
function renderLane(project, index) {
  const collapsed = laneCollapsed(project);
  const lane = el(
    "section",
    `lane ${project.status}${collapsed ? " collapsed" : ""}`,
  );
  const head = el("div", "lane-head");
  const toggle = el("button", "lane-toggle", collapsed ? "▸" : "▾");
  const details = el("button", "lane-project", project.name);
  const bodyId = `lane-body-${index}`;
  toggle.type = "button";
  toggle.setAttribute("aria-expanded", String(!collapsed));
  toggle.setAttribute("aria-controls", bodyId);
  toggle.setAttribute(
    "aria-label",
    `${collapsed ? "Expand" : "Collapse"} ${project.name}`,
  );
  toggle.addEventListener("click", () => setLaneCollapsed(project, !collapsed));
  details.type = "button";
  details.addEventListener("click", () => openDrawer(project));
  head.append(
    toggle,
    el("span", `pulse ${project.pulse ? "active" : ""}`),
    details,
    el("span", "badge", project.status),
    el("span", "path", project.worktree),
  );
  // What the session is for, next to which checkout it runs in. Two worktrees
  // of one repo are otherwise told apart only by a branch-ish path.
  if (project.plan_title) head.append(el("span", "subject", project.plan_title));
  head.append(el("span", "last", ago(project.last_activity)));
  lane.append(head);
  if (collapsed) lane.append(renderCompact(project));
  const scroll = el("div", "lane-scroll");
  scroll.id = bodyId;
  scroll.hidden = collapsed;
  const grid = el("div", "columns");
  const columnNodes = {};
  for (const column of columns) {
    const cell = el("div", "column");
    cell.dataset.column = column;
    columnNodes[column] = cell;
    grid.append(cell);
  }
  const seams = project.seams.length
    ? project.seams
    : [
        {
          id: "session",
          title: "Current session",
          stage: project.stage,
          state: project.status,
          last_activity: project.last_activity,
        },
      ];
  for (const seam of seams) {
    const column = stageColumns[seam.stage] || project.column || columns[0];
    (columnNodes[column] || columnNodes[columns[0]]).append(
      renderCard(project, seam),
    );
  }
  scroll.append(grid);
  lane.append(scroll);
  return lane;
}
function renderCompact(project) {
  const compact = el("button", "lane-compact");
  const current = project.current_seam;
  const latest = latestEvent(project);
  // A collapsed lane shows no cards, so the compact row carries the current
  // seam's counter in their place. current_seam holds only id/title/stage, so
  // the tracked seam has to be resolved for its start time. An empty cell
  // keeps the grid aligned when the lane has no current seam.
  const tracked = current
    ? project.seams.find((item) => item.id === current.id)
    : null;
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
        : `${project.seams.length} seam${project.seams.length === 1 ? "" : "s"}`,
    ),
    el("span", "compact-event", latest?.summary || "No recent event"),
  );
  if (project.git) {
    const git = el("span", "compact-git");
    git.append(
      document.createTextNode(`${project.git.files.length} files · `),
      el("span", "plus", `+${project.git.added}`),
      document.createTextNode(" "),
      el("span", "minus", `-${project.git.removed}`),
    );
    compact.append(git);
  }
  compact.addEventListener("click", () => openDrawer(project, current));
  return compact;
}
function renderCard(project, seam) {
  const card = el("article", "card");
  const title = el("div", "card-title");
  title.append(
    el(
      "span",
      `pulse ${project.pulse && seam.stage === project.stage ? "active" : ""}`,
    ),
    el("span", "", seam.title || seam.id),
  );
  card.append(title);
  const badges = el("div", "badges");
  badges.append(el("span", "badge stage", seam.stage));
  if (
    project.current_seam &&
    project.current_seam.id === seam.id &&
    latestAgent(project)
  )
    badges.append(el("span", "badge", latestAgent(project)));
  if (project.review_rounds)
    badges.append(
      el("span", "badge review", `review ${project.review_rounds}`),
    );
  // The seam's own runtime, not the lane's stage clock: every card in a lane
  // shares that clock, which says nothing about the individual seam.
  const runtime = runtimeNode(seam, "badge runtime");
  if (runtime.dataset.runtimeSince) laneTickers.push(runtime);
  badges.append(runtime);
  card.append(badges);
  const latest = latestEvent(project);
  if (latest) card.append(el("div", "event", latest.summary));
  if (project.git) {
    const git = el("div", "git");
    git.append(
      document.createTextNode(`${project.git.files.length} files · `),
      el("span", "plus", `+${project.git.added}`),
      document.createTextNode(" "),
      el("span", "minus", `-${project.git.removed}`),
    );
    card.append(git);
  }
  card.addEventListener("click", (event) => {
    event.stopPropagation();
    openDrawer(project, seam);
  });
  return card;
}
function latestEvent(project) {
  const events = project.recent_events.filter(
    (event) => event.detail?.stale !== true,
  );
  const candidates = events.length ? events : project.recent_events;
  return candidates.reduce(
    (latest, event) =>
      !latest || new Date(event.ts) > new Date(latest.ts) ? event : latest,
    null,
  );
}
function latestAgent(project) {
  return (
    [...project.recent_events].reverse().find((event) => event.agent)?.agent ||
    ""
  );
}
function seamLastMessage(project, seam) {
  return (
    project.recent_events
      .filter((event) => event.seam === seam.id)
      .reduce(
        (latest, event) =>
          !latest || new Date(event.ts) > new Date(latest) ? event.ts : latest,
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
  return project.recent_events
    .filter((event) => event.seam === seam.id)
    .sort((a, b) => new Date(b.ts) - new Date(a.ts));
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
    const run = event.detail?.run_id || new Date(event.ts).toLocaleString();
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
    item.append(
      el("time", "", `${new Date(event.ts).toLocaleString()} · ${event.kind}`),
      document.createTextNode(event.summary),
    );
    timeline.append(item);
  }
  root.append(timeline);
}
function appendSeamHeader(project, seam) {
  const runtime = runtimeNode(seam, "detail-runtime");
  if (runtime.dataset.runtimeSince) drawerTickers.push(runtime);
  drawerContent.append(
    el("div", "context-label", "Seam-specific"),
    el("h2", "drawer-title", seam.title || seam.id),
    el("div", "drawer-path", `Seam ${seam.id}`),
    detailGrid([
      ["Stage", seam.stage],
      ["Status", seam.display_status || seam.state],
      [seamFinished(seam) ? "Total runtime" : "Running for", runtime],
      ["Started", seam.first_seen ? new Date(seam.first_seen).toLocaleString() : ""],
      ["Kind", seam.kind],
      ["Tier", seam.tier],
      ["Checklist", seam.checklist],
      ["Commit", seam.commit],
      [
        "Last message",
        new Date(seamLastMessage(project, seam)).toLocaleString(),
      ],
    ]),
  );
}
function appendSeamArtifacts(project, seam) {
  const artifacts = artifactsForSeam(project, seam);
  const artifactSection = addSection(drawerContent, "Seam artifacts");
  if (!artifacts.length) {
    artifactSection.append(
      el("div", "event", "No plan or report path published yet."),
    );
    return;
  }
  const list = el("div", "artifact-list");
  for (const artifact of artifacts) {
    const button = el("button", "artifact-link");
    button.type = "button";
    button.append(
      el("span", "artifact-kind", artifact.kind),
      el("strong", "", artifact.label),
      el("span", "artifact-path", artifact.path),
      el("span", "artifact-open-icon", "Inspect →"),
    );
    button.addEventListener("click", () =>
      openArtifact(project, seam, artifact),
    );
    list.append(button);
  }
  artifactSection.append(list);
}
function verificationItem(verification) {
  const item = el("article", "verification");
  const result = verification.detail?.exit;
  item.append(
    el(
      "time",
      "",
      `${new Date(verification.ts).toLocaleString()} · ${verification.detail?.run_id || "verification"}`,
    ),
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
function renderSeamContext(project, seam) {
  appendSeamHeader(project, seam);
  appendSeamArtifacts(project, seam);
  const seamEvents = eventsForSeam(project, seam);
  appendSeamVerifications(seamEvents);

  const eventSection = addSection(drawerContent, "Seam events");
  appendTimeline(
    eventSection,
    seamEvents,
    "No seam-specific events published yet.",
  );
  drawerContent.append(el("div", "context-divider"));
}
async function openArtifact(project, seam, artifact) {
  selected = { project: project.id, seam: seam.id, artifact };
  drawerTickers = [];
  drawer.classList.add("open", "artifact-open");
  drawer.setAttribute("aria-hidden", "false");
  scrim.hidden = false;
  drawerContent.replaceChildren();
  const back = el("button", "artifact-back", "← Back to seam");
  back.type = "button";
  back.addEventListener("click", () => openDrawer(project, seam));
  const viewer = el("section", "artifact-viewer");
  const content = el("pre", "artifact-content", "Loading…");
  viewer.append(
    back,
    el("div", "context-label", artifact.kind),
    el("h2", "drawer-title", artifact.label),
    el("div", "drawer-path", artifact.path),
    content,
  );
  drawerContent.append(viewer);
  const query = new URLSearchParams({
    project: project.id,
    seam: seam.id,
    path: artifact.path,
  });
  try {
    const response = await fetch(`/api/artifact?${query}`);
    if (!response.ok) throw new Error(await response.text());
    const payload = await response.json();
    content.textContent = payload.content;
    if (payload.truncated) {
      viewer.insertBefore(
        el("div", "artifact-warning", "File truncated at 2 MiB."),
        content,
      );
    }
  } catch (error) {
    content.textContent = `Unable to load artifact: ${error.message}`;
  }
}
function appendProjectHeader(project) {
  drawerContent.append(
    el("div", "context-label", "Project / worktree"),
    el("h2", "context-title", project.name),
    ...(project.plan_title ? [el("div", "context-subject", project.plan_title)] : []),
    el("div", "drawer-path", project.project_root),
    detailGrid([
      ["Project stage", project.stage],
      ["Column", project.column],
      ["Status", project.status],
      ["Latest agent", latestAgent(project)],
      ["Stage time", elapsed(project.stage_started)],
      ["Worktree", project.worktree],
      ["SEAMS", project.seams_version],
    ]),
  );
}
function appendProjectSeams(project, seam) {
  const seamSection = addSection(
    drawerContent,
    seam ? "Project seams" : "Seams",
  );
  if (project.seams.length) {
    const ordered = [...project.seams].sort(
      (a, b) =>
        new Date(seamLastMessage(project, b)) -
        new Date(seamLastMessage(project, a)),
    );
    for (const item of ordered) {
      const row = el(
        "button",
        `file seam-row${seam?.id === item.id ? " selected" : ""}`,
      );
      const timestamp = seamLastMessage(project, item);
      row.type = "button";
      row.append(
        el("time", "seam-time", new Date(timestamp).toLocaleString()),
        el("span", "", `${item.id} ${item.title || ""}`.trim()),
        el("span", "badge stage", item.stage),
      );
      row.addEventListener("click", () => openDrawer(project, item));
      seamSection.append(row);
    }
  } else
    seamSection.append(el("div", "event", "No seam snapshots published yet."));
}
function appendGitWorktree(project) {
  if (project.git) {
    const gitSection = addSection(drawerContent, "Git worktree");
    const branch = el(
      "div",
      "event",
      `${project.git.branch || "detached"}${project.git.upstream ? ` → ${project.git.upstream}` : ""} · ahead ${project.git.ahead} / behind ${project.git.behind}`,
    );
    gitSection.append(branch);
    for (const file of project.git.files) {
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
}
function appendProjectEvents(project) {
  const eventsSection = addSection(drawerContent, "Project recent events");
  appendTimeline(
    eventsSection,
    [...project.recent_events].sort((a, b) => new Date(b.ts) - new Date(a.ts)),
    "No project events published yet.",
  );
  const latestDetail = [...project.recent_events]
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
function appendCompletedSessions(project) {
  if (project.completed_sessions.length) {
    const completed = addSection(drawerContent, "Completed sessions");
    for (const session of [...project.completed_sessions].reverse()) {
      const item = el("div", "summary-json");
      item.textContent = `${new Date(session.started).toLocaleString()} → ${new Date(session.completed).toLocaleString()}\n${JSON.stringify(session.summary, null, 2)}`;
      completed.append(item);
    }
  }
}
function openDrawer(project, seam) {
  selected = { project: project.id, seam: seam?.id, artifact: null };
  drawerTickers = [];
  drawer.classList.remove("artifact-open");
  drawerContent.replaceChildren();
  if (seam) renderSeamContext(project, seam);
  appendProjectHeader(project);
  appendProjectSeams(project, seam);
  appendGitWorktree(project);
  appendProjectEvents(project);
  appendCompletedSessions(project);
  drawer.classList.add("open");
  drawer.setAttribute("aria-hidden", "false");
  scrim.hidden = false;
}
function closeDrawer() {
  selected = null;
  drawerTickers = [];
  drawer.classList.remove("open", "artifact-open");
  drawer.setAttribute("aria-hidden", "true");
  scrim.hidden = true;
}
document.querySelector("#drawer-close").addEventListener("click", closeDrawer);
scrim.addEventListener("click", closeDrawer);
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") closeDrawer();
});
function connect() {
  const source = new EventSource("/api/events");
  const connection = document.querySelector(".connection");
  source.onopen = () => {
    connection.classList.add("live");
    document.querySelector("#connection-text").textContent = "live";
    load();
  };
  source.addEventListener("reload", load);
  source.onerror = () => {
    connection.classList.remove("live");
    document.querySelector("#connection-text").textContent = "reconnecting";
  };
}
load();
connect();
setInterval(tick, 1000);
setInterval(() => {
  if (Object.keys(projects).length) render();
}, 30000);
