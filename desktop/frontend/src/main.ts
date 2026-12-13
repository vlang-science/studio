import "./styles.css";
import { isBridgeAvailable } from "./vulpi_bridge";
import {
  addCell,
  exportStaticBundle,
  getHealth,
  getNotebook,
  listKernels,
  listWorkspaces,
  loadNotebook,
  loadWorkspace,
  onNotebookUpdated,
  runNotebook,
  saveWorkspace,
  updateCell,
  type KernelDescriptor,
  type Notebook,
  type NotebookCell,
  type StaticBundle,
  type StudioHealth,
} from "./studio_api";

type ThemeChoice = "auto" | "light" | "dark";

interface AppState {
  health: StudioHealth | null;
  kernels: KernelDescriptor[];
  notebook: Notebook | null;
  workspaces: string[];
  bundle: StaticBundle | null;
  theme: ThemeChoice;
  statusMessage: string;
  isError: boolean;
  busy: boolean;
}

const state: AppState = {
  health: null,
  kernels: [],
  notebook: null,
  workspaces: [],
  bundle: null,
  theme: "auto",
  statusMessage: "Initializing Vlang Science Studio...",
  isError: false,
  busy: false,
};

function sanitizeSvgElement(rawSvg: string): SVGSVGElement | null {
  const trimmed = rawSvg.trim();
  if (!trimmed) {
    return null;
  }
  const parser = new DOMParser();
  const doc = parser.parseFromString(trimmed, "image/svg+xml");
  const root = doc.documentElement;
  if (!root || root.tagName.toLowerCase() !== "svg") {
    return null;
  }
  const forbiddenTags = ["script", "iframe", "object", "embed", "foreignobject"];
  for (const tag of forbiddenTags) {
    doc.querySelectorAll(tag).forEach((el) => el.remove());
  }
  const all = [root, ...Array.from(root.querySelectorAll("*"))];
  for (const el of all) {
    for (const attr of Array.from(el.attributes)) {
      const name = attr.name.toLowerCase();
      const val = attr.value.trim().toLowerCase();
      if (
        name.startsWith("on") ||
        val.startsWith("javascript:") ||
        val.startsWith("vbscript:") ||
        val.startsWith("data:text/html")
      ) {
        el.removeAttribute(attr.name);
      }
    }
  }
  return document.importNode(root, true) as unknown as SVGSVGElement;
}

function applyTheme(theme: ThemeChoice): void {
  state.theme = theme;
  const root = document.documentElement;
  root.classList.remove("theme-dark", "theme-light");
  if (theme === "dark") {
    root.classList.add("theme-dark");
  } else if (theme === "light") {
    root.classList.add("theme-light");
  }
}

function setStatus(message: string, isError = false): void {
  state.statusMessage = message;
  state.isError = isError;
  render();
}

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className?: string,
  text?: string
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) {
    node.className = className;
  }
  if (text !== undefined) {
    node.textContent = text;
  }
  return node;
}

function buildCellCard(cell: NotebookCell): HTMLElement {
  const card = el("article", "cell-card");
  card.dataset.cellId = cell.id;

  const header = el("div", "cell-header");
  const titleRow = el("div", "cell-title-row");
  titleRow.append(
    el("strong", undefined, cell.title || cell.id),
    el("code", "badge", cell.kernel),
    el("span", `badge ${cell.status}`, cell.status)
  );
  if (cell.depends_on.length > 0) {
    titleRow.append(el("span", "badge", `deps: ${cell.depends_on.join(", ")}`));
  }
  header.append(titleRow);
  card.append(header);

  const paramInputs = new Map<string, HTMLInputElement>();
  const editorGrid = el("div", "cell-editor-grid");
  const paramKeys = Object.keys(cell.params).sort();
  for (const key of paramKeys) {
    const label = el("label", "field-label", `param:${key}`);
    const input = el("input", "field-input");
    input.type = "text";
    input.value = cell.params[key] ?? "";
    paramInputs.set(key, input);
    label.append(input);
    editorGrid.append(label);
  }

  let sourceInput: HTMLTextAreaElement | null = null;
  if (cell.kernel === "markdown.render" || cell.source.length > 0) {
    const label = el("label", "field-label", "source");
    sourceInput = el("textarea", "field-input");
    sourceInput.rows = 2;
    sourceInput.value = cell.source;
    label.append(sourceInput);
    editorGrid.append(label);
  }

  if (paramKeys.length > 0 || sourceInput !== null) {
    card.append(editorGrid);
  }

  const actions = el("div", "row-inline");
  const applyBtn = el("button", "btn", "Apply & Invalidate");
  applyBtn.type = "button";
  applyBtn.disabled = state.busy;
  applyBtn.addEventListener("click", async () => {
    const nextParams: Record<string, string> = {};
    for (const [k, input] of paramInputs.entries()) {
      nextParams[k] = input.value;
    }
    const nextSource = sourceInput ? sourceInput.value : cell.source;
    await withBusy(async () => {
      state.notebook = await updateCell(cell.id, nextParams, nextSource);
      setStatus(`Updated cell '${cell.id}' (marked transitive dependents dirty).`);
    });
  });
  actions.append(applyBtn);
  card.append(actions);

  if (cell.output.text) {
    card.append(el("pre", "cell-output-text", cell.output.text));
  }
  if (cell.output.svg) {
    const safeSvg = sanitizeSvgElement(cell.output.svg);
    if (safeSvg) {
      const frame = el("div", "cell-svg-frame");
      frame.append(safeSvg);
      card.append(frame);
    }
  }

  const footer = el("div", "cell-footer");
  const digestText = cell.output.digest_sha256
    ? `sha256: ${cell.output.digest_sha256.slice(0, 16)}…`
    : "unexecuted";
  footer.append(
    el("span", undefined, `v${cell.version} · ${cell.output.exec_ms.toFixed(2)} ms · ${cell.output.byte_len} B`),
    el("code", undefined, digestText)
  );
  card.append(footer);
  return card;
}

async function withBusy(fn: () => Promise<void>): Promise<void> {
  if (state.busy) {
    return;
  }
  state.busy = true;
  render();
  try {
    await fn();
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    setStatus(msg, true);
  } finally {
    state.busy = false;
    render();
  }
}

function render(): void {
  const root = document.getElementById("app");
  if (!root) {
    return;
  }
  root.replaceChildren();

  const shell = el("div", "studio-shell");
  const topbar = el("header", "studio-topbar");
  const brandGroup = el("div", "brand-group");
  brandGroup.append(el("h1", "brand-title", state.notebook?.title ?? "Vlang Science Studio"));
  const sandboxText = state.health
    ? `Sandbox Active · 0 Shell · 0 Network · ${state.health.kernel_count} Kernels`
    : "Sandbox Active";
  brandGroup.append(el("span", "sandbox-pill", sandboxText));

  const toolbar = el("div", "toolbar-actions");

  const runDirtyBtn = el("button", "btn btn-primary", "Run Dirty");
  runDirtyBtn.type = "button";
  runDirtyBtn.disabled = state.busy;
  runDirtyBtn.addEventListener("click", () =>
    withBusy(async () => {
      const res = await runNotebook(true);
      state.notebook = res.notebook;
      setStatus(
        `Executed ${res.summary.executed_cells.length} cell(s), skipped ${res.summary.skipped_cells.length} clean cell(s) in ${res.summary.total_ms.toFixed(2)} ms.`
      );
    })
  );

  const runAllBtn = el("button", "btn", "Run All");
  runAllBtn.type = "button";
  runAllBtn.disabled = state.busy;
  runAllBtn.addEventListener("click", () =>
    withBusy(async () => {
      const res = await runNotebook(false);
      state.notebook = res.notebook;
      setStatus(
        `Full recompute executed ${res.summary.executed_cells.length} cell(s) in ${res.summary.total_ms.toFixed(2)} ms.`
      );
    })
  );

  const exportBtn = el("button", "btn", "Export Static Bundle");
  exportBtn.type = "button";
  exportBtn.disabled = state.busy;
  exportBtn.addEventListener("click", () =>
    withBusy(async () => {
      state.bundle = await exportStaticBundle(state.notebook?.title ?? "");
      setStatus(`Exported zero-execution StaticBundle (sha256: ${state.bundle.bundle_sha256.slice(0, 16)}…).`);
    })
  );

  const themeSelect = el("select", "btn");
  themeSelect.setAttribute("aria-label", "Theme mode");
  for (const choice of ["auto", "light", "dark"] as const) {
    const opt = el("option", undefined, `Theme: ${choice}`);
    opt.value = choice;
    opt.selected = state.theme === choice;
    themeSelect.append(opt);
  }
  themeSelect.addEventListener("change", () => {
    applyTheme(themeSelect.value as ThemeChoice);
  });

  toolbar.append(runDirtyBtn, runAllBtn, exportBtn, themeSelect);
  topbar.append(brandGroup, toolbar);
  shell.append(topbar);

  const workspace = el("div", "studio-workspace");
  const sidebar = el("aside", "sidebar");

  // Registered Kernels
  const kernelSec = el("section", "panel-section");
  kernelSec.append(el("h2", undefined, `Typed Kernels (${state.kernels.length})`));
  const kernelUl = el("ul", "kernel-list");
  for (const k of state.kernels) {
    const li = el("li", "kernel-item");
    li.append(el("strong", undefined, `${k.id} (${k.domain})`), el("small", undefined, k.description));
    kernelUl.append(li);
  }
  kernelSec.append(kernelUl);
  sidebar.append(kernelSec);

  // Quick Add Cell
  const addSec = el("section", "panel-section");
  addSec.append(el("h2", undefined, "Add Sandboxed Cell"));
  const addIdInput = el("input", "field-input");
  addIdInput.placeholder = "cell id (e.g. notes_01)";
  const addTitleInput = el("input", "field-input");
  addTitleInput.placeholder = "title";
  const addKernelSelect = el("select", "field-input");
  for (const k of state.kernels) {
    const opt = el("option", undefined, k.id);
    opt.value = k.id;
    addKernelSelect.append(opt);
  }
  const addSourceInput = el("textarea", "field-input");
  addSourceInput.rows = 2;
  addSourceInput.placeholder = "Markdown source (for markdown.render)";
  const addBtn = el("button", "btn", "Add Cell");
  addBtn.type = "button";
  addBtn.disabled = state.busy;
  addBtn.addEventListener("click", () =>
    withBusy(async () => {
      const kernel = addKernelSelect.value || "markdown.render";
      const kindMap: Record<string, string> = {
        "markdown.render": "markdown",
        "vsl.stats_summary": "vsl_stats",
        "vsl.ode_harmonic": "vsl_ode",
        "vtl.tensor_summary": "vtl_tensor",
        "vql.bloch_circuit": "vql_bloch",
        "vql.qec_steane": "vql_qec",
        "vdl.frame_query": "vdl_query",
        "vsciml.pinn_poisson": "vsciml_pinn",
        "vsim.cartpole_lqr": "vsim_cartpole",
        "viz.line_plot": "viz_plot",
        "viz.pqc_risk": "viz_pqc_report",
        "viz.ai_trace": "viz_ai_trace",
      };
      state.notebook = await addCell({
        id: addIdInput.value.trim(),
        title: addTitleInput.value.trim() || addIdInput.value.trim(),
        kind: kindMap[kernel] ?? "markdown",
        kernel,
        depends_on: [],
        params: {},
        source: addSourceInput.value,
      });
      setStatus(`Added cell '${addIdInput.value.trim()}'.`);
    })
  );
  const addForm = el("div", "cells-stack");
  addForm.append(addIdInput, addTitleInput, addKernelSelect, addSourceInput, addBtn);
  addSec.append(addForm);
  sidebar.append(addSec);

  // Persistent Workspaces (.vnb.json via vulpi.plugins.storage)
  const wsSec = el("section", "panel-section");
  wsSec.append(el("h2", undefined, "Saved Workspaces"));
  const wsRow = el("div", "row-inline");
  const wsNameInput = el("input", "field-input");
  wsNameInput.placeholder = "workspace-name";
  wsNameInput.value = state.notebook?.id ?? "studio-session";
  const wsSaveBtn = el("button", "btn", "Save");
  wsSaveBtn.type = "button";
  wsSaveBtn.disabled = state.busy;
  wsSaveBtn.addEventListener("click", () =>
    withBusy(async () => {
      const name = wsNameInput.value.trim();
      await saveWorkspace(name);
      state.workspaces = await listWorkspaces();
      setStatus(`Saved workspace '${name}' via Vulpi storage.`);
    })
  );
  wsRow.append(wsNameInput, wsSaveBtn);
  wsSec.append(wsRow);
  const wsList = el("ul", "workspace-list");
  for (const ws of state.workspaces) {
    const li = el("li", "row-inline");
    const loadBtn = el("button", "btn", `Load: ${ws}`);
    loadBtn.type = "button";
    loadBtn.disabled = state.busy;
    loadBtn.addEventListener("click", () =>
      withBusy(async () => {
        state.notebook = await loadWorkspace(ws);
        setStatus(`Loaded workspace '${ws}' (outputs stripped & marked dirty for sandboxed re-run).`);
      })
    );
    li.append(loadBtn);
    wsList.append(li);
  }
  wsSec.append(wsList);
  sidebar.append(wsSec);

  // Main Canvas
  const main = el("main", "main-canvas");
  const banner = el("div", `status-banner${state.isError ? " error" : ""}`);
  banner.append(el("span", undefined, state.statusMessage));
  if (state.notebook) {
    banner.append(
      el(
        "code",
        undefined,
        `${state.notebook.id} · ${state.notebook.schema_version} · ${state.notebook.cells.length} cells`
      )
    );
  }
  main.append(banner);

  if (state.notebook) {
    const stack = el("div", "cells-stack");
    for (const cell of state.notebook.cells) {
      stack.append(buildCellCard(cell));
    }
    main.append(stack);
  }

  // .vnb.json import box
  const importPanel = el("section", "bundle-panel");
  importPanel.append(el("h2", undefined, "Import .vnb.json (Sandbox-Validated)"));
  const vnbInput = el("textarea", "bundle-textarea");
  vnbInput.placeholder = "Paste vnb/1.0 JSON here...";
  const importBtn = el("button", "btn", "Load .vnb.json");
  importBtn.type = "button";
  importBtn.disabled = state.busy;
  importBtn.addEventListener("click", () =>
    withBusy(async () => {
      state.notebook = await loadNotebook(vnbInput.value);
      setStatus("Loaded .vnb.json under SandboxPolicy (untrusted cached outputs stripped).");
    })
  );
  importPanel.append(vnbInput, importBtn);
  main.append(importPanel);

  if (state.bundle) {
    const bundlePanel = el("section", "bundle-panel");
    bundlePanel.append(
      el("h2", undefined, `Static Portal Bundle (sha256: ${state.bundle.bundle_sha256})`)
    );
    const out = el("textarea", "bundle-textarea");
    out.readOnly = true;
    out.value = state.bundle.html_fragment;
    bundlePanel.append(out);
    main.append(bundlePanel);
  }

  workspace.append(sidebar, main);
  shell.append(workspace);
  root.append(shell);
}

async function bootstrap(): Promise<void> {
  render();
  if (!isBridgeAvailable()) {
    setStatus(
      "Vulpi native bridge (window.__vulpi__) not detected. Open inside Vlang Science Studio Desktop.",
      true
    );
    return;
  }
  try {
    onNotebookUpdated((nb) => {
      state.notebook = nb;
      render();
    });
  } catch {
    // Listener optional in minimal mocks
  }
  await withBusy(async () => {
    const [health, kernels, notebook, workspaces] = await Promise.all([
      getHealth(),
      listKernels(),
      getNotebook(),
      listWorkspaces(),
    ]);
    state.health = health;
    state.kernels = kernels;
    state.notebook = notebook;
    state.workspaces = workspaces;
    setStatus("Connected to Vulpi IPC sandbox. Ready.");
  });
}

void bootstrap();
