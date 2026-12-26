import "./styles.css";
import {
  addCell,
  callMcpTool,
  clearExperiments,
  exportIpynb,
  exportPrintReport,
  exportStaticBundle,
  getHealth,
  getMcpServerCard,
  getNotebook,
  getPipeline,
  getSecurityStatus,
  getTerminalEngineInfo,
  importIpynb,
  listExperiments,
  listKernels,
  listMcpTools,
  listMcpUi,
  listTemplates,
  listWorkspaces,
  loadTemplate,
  loadWorkspace,
  onNotebookUpdated,
  pipelineToNotebook,
  readMcpUi,
  runNotebook,
  runPipeline,
  saveWorkspace,
  updateCell,
  type ExperimentRun,
  type KernelDescriptor,
  type McpToolInfo,
  type McpUiViewSpec,
  type Notebook,
  type SecurityStatus,
  type StudioHealth,
  type VisualPipeline,
  type WorkflowTemplate,
} from "./studio_api";
import { copyTextSafe, isBridgeAvailable, printOrExportPdfSafe } from "./vulpi_bridge";

type TabId = "hub" | "pipeline" | "notebook" | "experiments" | "mcp" | "security";
type ThemeSetting = "auto" | "light" | "dark" | "hc";

interface AppState {
  tab: TabId;
  theme: ThemeSetting;
  health: StudioHealth | null;
  kernels: KernelDescriptor[];
  templates: WorkflowTemplate[];
  notebook: Notebook | null;
  pipeline: VisualPipeline | null;
  experiments: ExperimentRun[];
  mcpTools: McpToolInfo[];
  mcpViews: McpUiViewSpec[];
  selectedMcpTool: string;
  mcpArgsJson: string;
  mcpLastOutput: string;
  selectedMcpViewSlug: string;
  mcpViewHtml: string;
  serverCardJson: string;
  security: SecurityStatus | null;
  workspaces: string[];
  statusMessage: string;
  statusIsError: boolean;
  terminalOpen: boolean;
  terminalLog: string[];
  terminalEngine: string;
  paletteOpen: boolean;
  paletteQuery: string;
  exportPreview: string;
}

const state: AppState = {
  tab: "hub",
  theme: "auto",
  health: null,
  kernels: [],
  templates: [],
  notebook: null,
  pipeline: null,
  experiments: [],
  mcpTools: [],
  mcpViews: [],
  selectedMcpTool: "vsl_solve_linear",
  mcpArgsJson: '{"a":[[4,1],[1,3]],"b":[5,4]}',
  mcpLastOutput: "",
  selectedMcpViewSlug: "workbench",
  mcpViewHtml: "",
  serverCardJson: "",
  security: null,
  workspaces: [],
  statusMessage: "Initializing Vlang Science Studio v0.3.0...",
  statusIsError: false,
  terminalOpen: false,
  terminalLog: ["Vlang Science Studio Witty Terminal ready. Type 'help' or run bounded commands."],
  terminalEngine: "initializing",
  paletteOpen: false,
  paletteQuery: "",
  exportPreview: "",
};

const DOMAINS = [
  { id: "vsl", name: "VSL", desc: "Linear algebra, ODE RK45, 1D FFT, statistics, roots & classical ML" },
  { id: "vtl", name: "VTL", desc: "Tensors, SVD, covariance, autograd gradcheck & layer FLOPs" },
  { id: "vdl", name: "VDL", desc: "Columnar DataFrames, LazyFrame plans, HyperLogLog & SpaceSaving sketches" },
  { id: "vql", name: "VQL", desc: "Statevector, density matrix + Kraus noise, OpenQASM 3, QEC & VQE/QAOA" },
  { id: "vpqc", name: "VPQC", desc: "Zero-secret FIPS 203/204/205 self-test & NIST IR 8547 migration audit" },
  { id: "llama", name: "llama.v", desc: "GGUF v2/v3 inspection & quantization / GQA KV-cache VRAM budgets" },
  { id: "langchainv", name: "LangChainV", desc: "Redacted prompts, LSH/SimHash deduplication & OTLP eval traces" },
  { id: "vsciml", name: "VSciML", desc: "1D Poisson & Heat PINNs, Neural ODE adjoints, SINDy & Laplace UQ" },
  { id: "vsim", name: "VSim", desc: "Simulation-only CartPole LQR, DoublePendulum, MPC & RL safety envelopes" },
  { id: "mcp", name: "Science-MCP", desc: "Embedded 32 bounded MCP tools + 10 WCAG 2.2 AA ui:// MCP Apps" },
];

function esc(raw: string): string {
  return String(raw)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function setStatus(msg: string, isError = false): void {
  state.statusMessage = msg;
  state.statusIsError = isError;
  render();
}

function applyTheme(theme: ThemeSetting): void {
  state.theme = theme;
  const root = document.documentElement;
  root.classList.remove("theme-light", "theme-dark", "theme-hc");
  if (theme === "light") root.classList.add("theme-light");
  if (theme === "dark") root.classList.add("theme-dark");
  if (theme === "hc") root.classList.add("theme-hc");
  render();
}

async function refreshAll(): Promise<void> {
  try {
    const [health, kernels, templates, notebook, pipeline, experiments, mcpTools, mcpViews, security, workspaces, termInfo] =
      await Promise.all([
        getHealth(),
        listKernels(),
        listTemplates(),
        getNotebook(),
        getPipeline(),
        listExperiments(),
        listMcpTools(),
        listMcpUi(),
        getSecurityStatus(),
        listWorkspaces(),
        getTerminalEngineInfo(),
      ]);
    state.health = health;
    state.kernels = kernels;
    state.templates = templates;
    state.notebook = notebook;
    state.pipeline = pipeline;
    state.experiments = experiments;
    state.mcpTools = mcpTools;
    state.mcpViews = mcpViews;
    state.security = security;
    state.workspaces = workspaces;
    state.terminalEngine = termInfo;
    try {
      state.serverCardJson = await getMcpServerCard();
    } catch {
      state.serverCardJson = "";
    }
    const mode = isBridgeAvailable() ? "Vulpi v0.25.0 Native Desktop" : "Loopback Browser Mode";
    setStatus(
      `Ready (${mode}) - ${kernels.length} kernels, ${mcpTools.length} MCP tools, ${mcpViews.length} MCP Apps, ${templates.length} domain templates.`
    );
  } catch (err) {
    setStatus(`Startup notice: ${String(err)}`, true);
  }
}

async function handleLoadTemplate(templateId: string): Promise<void> {
  try {
    setStatus(`Loading starter template ${templateId}...`);
    const res = await loadTemplate(templateId);
    state.notebook = res.notebook;
    state.pipeline = await getPipeline();
    state.experiments = await listExperiments();
    state.tab = "notebook";
    setStatus(
      `Loaded template '${res.notebook.title}' (${res.summary.executed_cells.length} cells executed in ${res.summary.total_ms.toFixed(1)} ms).`
    );
  } catch (err) {
    setStatus(`Template load failed: ${String(err)}`, true);
  }
}

async function handleRunNotebook(onlyDirty: boolean): Promise<void> {
  try {
    setStatus(onlyDirty ? "Running dirty cells in parallel waves..." : "Running full DAG in parallel waves...");
    const res = await runNotebook(onlyDirty, true);
    state.notebook = res.notebook;
    state.pipeline = await getPipeline();
    state.experiments = await listExperiments();
    setStatus(
      `Executed ${res.summary.executed_cells.length} cell(s), skipped ${res.summary.skipped_cells.length}, in ${res.summary.total_ms.toFixed(2)} ms.`
    );
  } catch (err) {
    setStatus(`Notebook run failed: ${String(err)}`, true);
  }
}

async function handleRunPipeline(): Promise<void> {
  if (!state.pipeline) return;
  try {
    setStatus(`Executing visual pipeline '${state.pipeline.title}'...`);
    const res = await runPipeline(state.pipeline);
    state.pipeline = res.pipeline;
    state.experiments = await listExperiments();
    setStatus(
      `Visual pipeline ran ${res.order.length} nodes in ${res.summary.total_ms.toFixed(2)} ms (${res.order.join(" -> ")}).`
    );
  } catch (err) {
    setStatus(`Pipeline execution failed: ${String(err)}`, true);
  }
}

async function handleConvertPipelineToNotebook(): Promise<void> {
  if (!state.pipeline) return;
  try {
    state.notebook = await pipelineToNotebook(state.pipeline);
    state.tab = "notebook";
    setStatus("Converted Visual Pipeline to Reactive Notebook (.vnb.json).");
  } catch (err) {
    setStatus(`Conversion failed: ${String(err)}`, true);
  }
}

async function handleSelectMcpView(slug: string): Promise<void> {
  state.selectedMcpViewSlug = slug;
  try {
    const view = await readMcpUi(slug);
    state.mcpViewHtml = view.html;
    setStatus(`Loaded sandboxed MCP App ui://vlang-science/${slug} (zero network CSP).`);
  } catch (err) {
    setStatus(`Failed to load MCP App ${slug}: ${String(err)}`, true);
  }
}

async function handleCallMcpTool(): Promise<void> {
  try {
    setStatus(`Calling Science-MCP tool '${state.selectedMcpTool}'...`);
    const res = await callMcpTool(state.selectedMcpTool, state.mcpArgsJson);
    state.mcpLastOutput = res.result;
    if (res.ui_uri && res.ui_uri.startsWith("ui://vlang-science/")) {
      const slug = res.ui_uri.replace("ui://vlang-science/", "");
      await handleSelectMcpView(slug);
      const frame = document.getElementById("mcp-app-frame") as HTMLIFrameElement | null;
      if (frame) {
        const deliver = (): void => {
          frame.contentWindow?.postMessage(
            {
              jsonrpc: "2.0",
              method: "ui/notifications/tool-result",
              params: { tool: res.tool, content: [{ type: "text", text: res.result }] },
            },
            "*"
          );
        };
        frame.addEventListener("load", deliver, { once: true });
      }
    }
    setStatus(`Science-MCP tool '${res.tool}' completed cleanly.`);
  } catch (err) {
    setStatus(`MCP tool error: ${String(err)}`, true);
  }
}

function handleTerminalCommand(cmd: string): void {
  const clean = cmd.trim();
  if (!clean) return;
  state.terminalLog.push(`$ ${clean}`);
  if (clean === "help") {
    state.terminalLog.push("Commands: help | status | kernels | mcp-tools | templates | clear");
  } else if (clean === "clear") {
    state.terminalLog = [];
  } else if (clean === "status") {
    state.terminalLog.push(
      `Studio v0.3.0 | engine=${state.terminalEngine} | kernels=${state.kernels.length} | mcp_tools=${state.mcpTools.length}`
    );
  } else if (clean === "kernels") {
    state.terminalLog.push(state.kernels.map((k) => `${k.id} [${k.domain}]`).join("\n"));
  } else if (clean === "mcp-tools") {
    state.terminalLog.push(state.mcpTools.map((t) => `${t.name} -> ${t.ui_uri}`).join("\n"));
  } else if (clean === "templates") {
    state.terminalLog.push(state.templates.map((t) => `${t.id}: ${t.title}`).join("\n"));
  } else {
    state.terminalLog.push(
      `Bounded console: '${clean}' is not a built-in workbench command. Use Vulpi Desktop terminal capability for confined OS shells.`
    );
  }
  render();
}

function renderHubTab(): string {
  const h = state.health;
  const domainCards = DOMAINS.map((d) => {
    const kCount = state.kernels.filter((k) => k.domain === d.id).length;
    const tpl = state.templates.find((t) => t.domain === d.id);
    return `
      <article class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:0.5rem;">
          <h3>${esc(d.name)}</h3>
          <span class="pill pill-accent">${kCount} kernels</span>
        </div>
        <p class="muted">${esc(d.desc)}</p>
        ${
          tpl
            ? `<button class="btn btn-primary btn-sm" data-load-template="${esc(tpl.id)}">Launch 1-Click Starter</button>`
            : `<button class="btn btn-sm" data-switch-tab="mcp">Open MCP Tools</button>`
        }
      </article>
    `;
  }).join("");

  const templateCards = state.templates
    .map(
      (tpl) => `
      <article class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:0.4rem;">
          <h4>${esc(tpl.title)}</h4>
          <span class="pill">${esc(tpl.domain)}</span>
        </div>
        <p class="muted">${esc(tpl.description)}</p>
        <div style="display:flex;gap:0.45rem;flex-wrap:wrap;align-items:center;">
          <button class="btn btn-primary btn-sm" data-load-template="${esc(tpl.id)}">Run Template</button>
          <span class="muted">${tpl.pipeline.nodes.length} nodes</span>
        </div>
      </article>
    `
    )
    .join("");

  return `
    <section aria-label="Ecosystem Overview">
      <div class="metric-strip">
        <div class="metric-tile"><div class="metric-val">${h?.kernel_count ?? state.kernels.length}</div><div class="muted">Bounded Kernels</div></div>
        <div class="metric-tile"><div class="metric-val">${h?.mcp_tool_count ?? state.mcpTools.length}</div><div class="muted">Science-MCP Tools</div></div>
        <div class="metric-tile"><div class="metric-val">${h?.mcp_ui_count ?? state.mcpViews.length}</div><div class="muted">WCAG MCP Apps</div></div>
        <div class="metric-tile"><div class="metric-val">${state.templates.length}</div><div class="muted">10-Domain Starters</div></div>
        <div class="metric-tile"><div class="metric-val">${h?.wired_plugins?.length ?? 0}</div><div class="muted">Vulpi v0.25 Plugins</div></div>
      </div>

      <h2 style="margin:0 0 0.6rem 0;font-size:1.1rem;">10-Domain Vlang Science Ecosystem Hub</h2>
      <div class="grid-cards" style="margin-bottom:1.4rem;">${domainCards}</div>

      <h2 style="margin:0 0 0.6rem 0;font-size:1.1rem;">1-Click Starter Template Gallery</h2>
      <div class="grid-cards">${templateCards}</div>
    </section>
  `;
}

function renderPipelineTab(): string {
  const pipe = state.pipeline;
  if (!pipe) {
    return `<div class="card"><p class="muted">No visual pipeline loaded yet.</p></div>`;
  }
  const kernelOptions = state.kernels
    .map((k) => `<option value="${esc(k.id)}">[${esc(k.domain)}] ${esc(k.id)}</option>`)
    .join("");
  const nodeOptions = pipe.nodes
    .map((n) => `<option value="${esc(n.id)}">${esc(n.id)} (${esc(n.label)})</option>`)
    .join("");

  const nodesHtml = pipe.nodes
    .map((n) => {
      const incoming = pipe.edges.filter((e) => e.to_node === n.id).map((e) => e.from_node);
      const isSimOnly = n.kernel.startsWith("vsim.");
      return `
        <article class="pipeline-node ${esc(n.status)}">
          <div style="display:flex;justify-content:space-between;align-items:center;gap:0.4rem;">
            <strong>${esc(n.label || n.id)}</strong>
            <span class="pill ${n.status === "executed" ? "pill-ok" : ""}">${esc(n.status)}</span>
          </div>
          <div class="muted" style="margin:0.25rem 0;"><code>${esc(n.kernel)}</code> (${esc(n.domain)})</div>
          <div class="muted">Inputs: ${incoming.length ? esc(incoming.join(", ")) : "root"}</div>
          ${isSimOnly ? `<div style="margin-top:0.3rem;"><span class="pill pill-ok">simulation_only: true</span></div>` : ""}
          ${n.output?.text ? `<p class="muted" style="margin:0.45rem 0 0 0;">${esc(n.output.text)}</p>` : ""}
          ${n.output?.svg ? `<div class="cell-svg">${n.output.svg}</div>` : ""}
        </article>
      `;
    })
    .join("");

  const edgesSummary = pipe.edges.length
    ? pipe.edges.map((e) => `${e.from_node} -> ${e.to_node}`).join(" | ")
    : "No edges yet (independent parallel roots)";

  return `
    <section class="split-layout" aria-label="Visual Node-Flow Pipeline Builder">
      <aside class="card">
        <h3>Add Pipeline Node</h3>
        <div class="field">
          <label for="pipe-node-id">Node ID</label>
          <input id="pipe-node-id" placeholder="node_fft_1" />
        </div>
        <div class="field">
          <label for="pipe-node-label">Label</label>
          <input id="pipe-node-label" placeholder="Spectral Analysis" />
        </div>
        <div class="field">
          <label for="pipe-node-kernel">Typed Domain Kernel (36 available)</label>
          <select id="pipe-node-kernel">${kernelOptions}</select>
        </div>
        <div class="field">
          <label for="pipe-node-parent">Connect From Upstream Node (optional)</label>
          <select id="pipe-node-parent"><option value="">(root node)</option>${nodeOptions}</select>
        </div>
        <div style="display:flex;gap:0.45rem;flex-wrap:wrap;">
          <button class="btn btn-primary" id="btn-pipe-add-node">Add Node</button>
          <button class="btn" id="btn-pipe-run">Run Pipeline</button>
          <button class="btn" id="btn-pipe-to-nb">Convert to Notebook</button>
        </div>
      </aside>
      <div>
        <div class="card" style="margin-bottom:0.85rem;">
          <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem;">
            <div>
              <h3 style="margin:0;">${esc(pipe.title)}</h3>
              <div class="muted">DAG Edges: ${esc(edgesSummary)}</div>
            </div>
            <div style="display:flex;gap:0.45rem;">
              <button class="btn btn-primary btn-sm" id="btn-pipe-run-top">Run Parallel DAG</button>
              <button class="btn btn-sm" id="btn-pipe-sync-nb">Sync From Notebook</button>
            </div>
          </div>
        </div>
        <div class="pipeline-canvas-wrap">
          <div class="pipeline-node-grid">${nodesHtml}</div>
        </div>
      </div>
    </section>
  `;
}

function renderNotebookTab(): string {
  const nb = state.notebook;
  if (!nb) {
    return `<div class="card"><p class="muted">No active notebook.</p></div>`;
  }
  const kernelOptions = state.kernels
    .map((k) => `<option value="${esc(k.id)}">[${esc(k.domain)}] ${esc(k.id)}</option>`)
    .join("");

  const cellsHtml = nb.cells
    .map((c) => {
      const statusClass = c.status === "executed" ? "pill-ok" : c.status === "failed" ? "pill-warn" : "";
      const isSim = c.kernel.startsWith("vsim.");
      const isPqc = c.kernel.startsWith("vpqc.") || c.kernel === "viz.pqc_risk";
      return `
        <article class="cell-card">
          <div class="cell-header">
            <div>
              <strong>${esc(c.title || c.id)}</strong>
              <code style="margin-left:0.45rem;">${esc(c.kernel)}</code>
              <span class="pill ${statusClass}" style="margin-left:0.4rem;">${esc(c.status)}</span>
              ${isSim ? `<span class="pill pill-ok" style="margin-left:0.35rem;">simulation_only</span>` : ""}
              ${isPqc ? `<span class="pill pill-accent" style="margin-left:0.35rem;">zero-secret</span>` : ""}
            </div>
            <div class="muted">
              id: <code>${esc(c.id)}</code>
              ${c.depends_on.length ? ` | deps: ${esc(c.depends_on.join(", "))}` : ""}
              ${c.output.exec_ms ? ` | ${c.output.exec_ms.toFixed(2)} ms` : ""}
            </div>
          </div>
          ${c.source ? `<pre class="code-block">${esc(c.source)}</pre>` : ""}
          ${c.output.text ? `<p style="margin:0.45rem 0;">${esc(c.output.text)}</p>` : ""}
          ${c.output.svg ? `<div class="cell-svg">${c.output.svg}</div>` : ""}
          ${c.output.json_payload ? `<details><summary class="muted">Structured JSON Output (${c.output.byte_len} bytes)</summary><pre class="code-block">${esc(c.output.json_payload)}</pre></details>` : ""}
          <div style="display:flex;gap:0.45rem;margin-top:0.5rem;flex-wrap:wrap;">
            <button class="btn btn-sm" data-copy-cell="${esc(c.id)}">Copy Output</button>
            <button class="btn btn-sm" data-mark-dirty="${esc(c.id)}">Re-evaluate Cell</button>
          </div>
        </article>
      `;
    })
    .join("");

  return `
    <section class="split-layout" aria-label="Reactive Notebook Workbench">
      <aside class="card">
        <h3>Add Reactive Cell</h3>
        <div class="field">
          <label for="cell-id">Cell ID</label>
          <input id="cell-id" placeholder="fft_check" />
        </div>
        <div class="field">
          <label for="cell-title">Title</label>
          <input id="cell-title" placeholder="FFT Spectrum Analysis" />
        </div>
        <div class="field">
          <label for="cell-kernel">Kernel (36 domains)</label>
          <select id="cell-kernel">${kernelOptions}</select>
        </div>
        <div class="field">
          <label for="cell-deps">Depends On (comma-separated)</label>
          <input id="cell-deps" placeholder="ode_sim" />
        </div>
        <div class="field">
          <label for="cell-source">Markdown or JSON Args</label>
          <textarea id="cell-source" rows="3" placeholder="Optional markdown or JSON parameters"></textarea>
        </div>
        <button class="btn btn-primary" id="btn-add-cell">Add Cell to DAG</button>

        <hr style="border:none;border-top:1px solid var(--vs-border);margin:1rem 0;" />
        <h3>Export &amp; Interop</h3>
        <div style="display:flex;flex-direction:column;gap:0.45rem;">
          <button class="btn btn-sm" id="btn-export-ipynb">Export Jupyter .ipynb</button>
          <button class="btn btn-sm" id="btn-export-static">Export Static Portal Bundle</button>
          <button class="btn btn-sm" id="btn-export-pdf">Print / Export PDF Report</button>
          <button class="btn btn-sm" id="btn-save-ws">Save Desktop Workspace</button>
        </div>
        ${
          state.workspaces.length
            ? `<div style="margin-top:0.7rem;"><div class="muted">Saved Workspaces:</div>${state.workspaces
                .map((w) => `<button class="btn btn-sm" style="margin:0.2rem 0.2rem 0 0;" data-load-ws="${esc(w)}">${esc(w)}</button>`)
                .join("")}</div>`
            : ""
        }
      </aside>
      <div>
        <div class="card" style="margin-bottom:0.85rem;">
          <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem;">
            <div>
              <h2 style="margin:0;font-size:1.12rem;">${esc(nb.title)}</h2>
              <div class="muted">${esc(nb.description)} | ${nb.cells.length} cells | schema ${esc(nb.schema_version)}</div>
            </div>
            <div style="display:flex;gap:0.45rem;flex-wrap:wrap;">
              <button class="btn btn-primary btn-sm" id="btn-run-dirty">Run Dirty</button>
              <button class="btn btn-sm" id="btn-run-all">Run All (Parallel)</button>
            </div>
          </div>
        </div>
        ${state.exportPreview ? `<div class="card" style="margin-bottom:0.85rem;"><h4>Export Preview</h4><pre class="code-block">${esc(state.exportPreview.slice(0, 4000))}</pre></div>` : ""}
        ${cellsHtml}
      </div>
    </section>
  `;
}

function renderExperimentsTab(): string {
  const rows = state.experiments
    .slice()
    .reverse()
    .map(
      (r) => `
      <tr>
        <td><code>${esc(r.id)}</code></td>
        <td><strong>${esc(r.notebook_title)}</strong><div class="muted">${esc(r.notebook_id)}</div></td>
        <td>${r.executed_count}</td>
        <td>${r.skipped_count}</td>
        <td>${r.total_ms.toFixed(2)} ms</td>
        <td>${esc(r.timestamp_utc)}</td>
      </tr>
    `
    )
    .join("");

  return `
    <section class="card" aria-label="Experiment and Run Tracker">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:0.75rem;flex-wrap:wrap;gap:0.5rem;">
        <div>
          <h2 style="margin:0;font-size:1.1rem;">Experiment &amp; Run Tracker</h2>
          <div class="muted">Backed by Vulpi plugin-sql (SQLite named queries &amp; schema migrations) with in-memory fallback.</div>
        </div>
        <button class="btn btn-sm" id="btn-clear-exp">Clear Runs</button>
      </div>
      ${
        state.experiments.length
          ? `<table class="data-table"><thead><tr><th>Run ID</th><th>Notebook / Pipeline</th><th>Executed</th><th>Skipped</th><th>Duration</th><th>Timestamp (UTC)</th></tr></thead><tbody>${rows}</tbody></table>`
          : `<p class="muted">No experiment runs recorded yet. Run a notebook or pipeline to track metrics and timings.</p>`
      }
    </section>
  `;
}

function renderMcpTab(): string {
  const toolOptions = state.mcpTools
    .map(
      (t) =>
        `<option value="${esc(t.name)}" ${t.name === state.selectedMcpTool ? "selected" : ""}>${esc(t.name)} - ${esc(t.title)}</option>`
    )
    .join("");

  const viewButtons = state.mcpViews
    .map(
      (v) =>
        `<button class="btn btn-sm ${v.slug === state.selectedMcpViewSlug ? "btn-primary" : ""}" data-mcp-view="${esc(v.slug)}">${esc(v.slug)}</button>`
    )
    .join("");

  const currentTool = state.mcpTools.find((t) => t.name === state.selectedMcpTool);

  return `
    <section class="split-layout" aria-label="Embedded Science-MCP v0.2.0 and MCP Apps">
      <aside class="card">
        <h3>Science-MCP Tool Runner (${state.mcpTools.length} Tools)</h3>
        <div class="field">
          <label for="mcp-tool-select">Bounded Tool</label>
          <select id="mcp-tool-select">${toolOptions}</select>
        </div>
        ${currentTool ? `<p class="muted">${esc(currentTool.description)}</p>` : ""}
        <div class="field">
          <label for="mcp-tool-args">JSON Arguments</label>
          <textarea id="mcp-tool-args" rows="6">${esc(state.mcpArgsJson)}</textarea>
        </div>
        <button class="btn btn-primary" id="btn-mcp-run">Run MCP Tool</button>
        ${state.mcpLastOutput ? `<h4 style="margin-top:0.85rem;">Result</h4><pre class="code-block">${esc(state.mcpLastOutput)}</pre>` : ""}
      </aside>
      <div class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem;margin-bottom:0.6rem;">
          <div>
            <h3 style="margin:0;">Sandboxed MCP Apps (<code>ui://vlang-science/*</code>)</h3>
            <div class="muted">Rendered inside zero-network isolated sandbox frame with MCP Apps postMessage protocol.</div>
          </div>
        </div>
        <div style="display:flex;gap:0.35rem;flex-wrap:wrap;margin-bottom:0.75rem;">${viewButtons}</div>
        ${
          state.mcpViewHtml
            ? `<iframe id="mcp-app-frame" class="mcp-frame" title="Sandboxed MCP App View" sandbox="allow-scripts" srcdoc="${esc(state.mcpViewHtml)}"></iframe>`
            : `<p class="muted">Select any of the 10 embedded WCAG 2.2 AA MCP App views above (or run an MCP tool) to launch its interactive visualizer.</p>`
        }
      </div>
    </section>
  `;
}

function renderSecurityTab(): string {
  const sec = state.security;
  return `
    <section class="grid-cards" aria-label="Security and Vulpi Diagnostics">
      <article class="card">
        <h3>Hard SandboxPolicy Invariants</h3>
        <ul>
          <li><code>allow_shell</code>: <strong>false</strong></li>
          <li><code>allow_network</code>: <strong>false</strong></li>
          <li><code>allow_arbitrary_codegen</code>: <strong>false</strong></li>
          <li><code>max_cells</code>: <strong>${sec?.sandbox.max_cells ?? 64}</strong></li>
          <li><code>require_sandbox</code>: <strong>${String(sec?.require_sandbox ?? true)}</strong></li>
          <li><code>freeze_prototype</code>: <strong>${String(sec?.freeze_prototype ?? true)}</strong></li>
        </ul>
      </article>
      <article class="card">
        <h3>Multi-Window Capability Isolation</h3>
        <ul>
          <li><code>main</code> workbench window: <strong>${sec?.windows.main_commands ?? 0}</strong> allowlisted IPC commands</li>
          <li><code>inspector</code> detached popout: <strong>${sec?.windows.inspector_commands ?? 0}</strong> read-only commands</li>
          <li><code>mcp-app</code> ChildWebview sandbox: <strong>${sec?.windows.mcp_app_commands ?? 0}</strong> MCP-only commands (0 native plugins)</li>
          <li>Deep-link scheme: <code>${esc(sec?.deep_link_scheme ?? "vlang-studio")}://</code></li>
          <li>File associations: <code>${esc((sec?.file_associations ?? []).join(", "))}</code></li>
        </ul>
      </article>
      <article class="card">
        <h3>Wired Vulpi v0.25.0 Plugins (${sec?.wired_plugins.length ?? 0})</h3>
        <div style="display:flex;gap:0.3rem;flex-wrap:wrap;">
          ${(sec?.wired_plugins ?? []).map((p) => `<span class="pill">${esc(p)}</span>`).join("")}
        </div>
      </article>
      <article class="card">
        <h3>Embedded Science-MCP Server Card</h3>
        <pre class="code-block">${esc(state.serverCardJson || "Server card available at /.well-known/mcp/server-card.json")}</pre>
      </article>
    </section>
  `;
}

function renderCommandPalette(): string {
  if (!state.paletteOpen) return "";
  const q = state.paletteQuery.trim().toLowerCase();
  const actions: Array<{ id: string; label: string; hint: string }> = [
    { id: "tab:hub", label: "Go to Ecosystem Hub & Templates", hint: "Tab" },
    { id: "tab:pipeline", label: "Go to Visual Node-Flow Pipeline", hint: "Tab" },
    { id: "tab:notebook", label: "Go to Reactive Notebook", hint: "Tab" },
    { id: "tab:experiments", label: "Go to Experiment & Run Tracker", hint: "Tab" },
    { id: "tab:mcp", label: "Go to AI & MCP Apps (32 Tools)", hint: "Tab" },
    { id: "tab:security", label: "Go to Security & Diagnostics", hint: "Tab" },
    { id: "run:dirty", label: "Run Dirty Notebook Cells (Parallel)", hint: "Run" },
    { id: "run:all", label: "Run All Notebook Cells (Parallel)", hint: "Run" },
    { id: "toggle:terminal", label: "Toggle Witty Terminal Drawer", hint: "Terminal" },
    { id: "theme:light", label: "Switch Theme: Light (WCAG AA)", hint: "Theme" },
    { id: "theme:dark", label: "Switch Theme: Dark (WCAG AA)", hint: "Theme" },
    { id: "theme:hc", label: "Switch Theme: High Contrast", hint: "Theme" },
    ...state.templates.map((t) => ({
      id: `tpl:${t.id}`,
      label: `Load Template: ${t.title}`,
      hint: t.domain,
    })),
  ].filter((a) => !q || a.label.toLowerCase().includes(q) || a.hint.toLowerCase().includes(q));

  return `
    <div class="palette-backdrop" id="palette-backdrop" role="dialog" aria-modal="true" aria-label="Command Palette">
      <div class="palette-dialog">
        <input id="palette-input" style="width:100%;padding:0.55rem 0.75rem;border:1px solid var(--vs-border);border-radius:8px;" placeholder="Type a command, tab, theme, or 10-domain starter template..." value="${esc(state.paletteQuery)}" />
        <ul class="palette-list">
          ${actions
            .slice(0, 14)
            .map(
              (a) =>
                `<li><button class="palette-item" data-palette-action="${esc(a.id)}"><span>${esc(a.label)}</span><span class="pill">${esc(a.hint)}</span></button></li>`
            )
            .join("")}
        </ul>
      </div>
    </div>
  `;
}

function render(): void {
  const root = document.getElementById("app");
  if (!root) return;

  const tabs: Array<{ id: TabId; label: string }> = [
    { id: "hub", label: "Ecosystem Hub" },
    { id: "pipeline", label: "Visual Pipeline" },
    { id: "notebook", label: "Reactive Notebook" },
    { id: "experiments", label: `Experiments (${state.experiments.length})` },
    { id: "mcp", label: `AI & MCP Apps (${state.mcpTools.length})` },
    { id: "security", label: "Security & Vulpi" },
  ];

  let tabBody = "";
  if (state.tab === "hub") tabBody = renderHubTab();
  else if (state.tab === "pipeline") tabBody = renderPipelineTab();
  else if (state.tab === "notebook") tabBody = renderNotebookTab();
  else if (state.tab === "experiments") tabBody = renderExperimentsTab();
  else if (state.tab === "mcp") tabBody = renderMcpTab();
  else tabBody = renderSecurityTab();

  root.innerHTML = `
    <div class="studio-shell">
      <header class="studio-topbar">
        <div class="brand-group">
          <span class="brand-mark" aria-hidden="true">VS</span>
          <h1 class="brand-title">Vlang Science Studio</h1>
          <span class="pill pill-ok">Hard Sandbox</span>
          <span class="pill pill-accent">Vulpi v0.25 + Science-MCP v0.2</span>
        </div>
        <div class="toolbar-actions">
          <button class="btn btn-primary btn-sm" id="top-run-dirty">Run Dirty</button>
          <button class="btn btn-sm" id="top-palette">Commands (Ctrl+K)</button>
          <button class="btn btn-sm" id="top-terminal">${state.terminalOpen ? "Hide" : "Show"} Terminal</button>
          <select id="theme-select" aria-label="Color Theme" class="btn btn-sm">
            <option value="auto" ${state.theme === "auto" ? "selected" : ""}>Theme: Auto</option>
            <option value="light" ${state.theme === "light" ? "selected" : ""}>Theme: Light</option>
            <option value="dark" ${state.theme === "dark" ? "selected" : ""}>Theme: Dark</option>
            <option value="hc" ${state.theme === "hc" ? "selected" : ""}>Theme: High Contrast</option>
          </select>
        </div>
      </header>

      <nav class="nav-tabs" role="tablist" aria-label="Studio Workbench Sections">
        ${tabs
          .map(
            (t) =>
              `<button class="nav-tab" role="tab" aria-selected="${state.tab === t.id ? "true" : "false"}" data-switch-tab="${t.id}">${esc(t.label)}</button>`
          )
          .join("")}
      </nav>

      <main class="studio-main">
        <div class="status-banner ${state.statusIsError ? "error" : ""}" role="status" aria-live="polite">
          <span>${esc(state.statusMessage)}</span>
          <button class="btn btn-sm" id="btn-refresh-all">Refresh</button>
        </div>
        ${tabBody}
      </main>

      ${
        state.terminalOpen
          ? `<section class="terminal-drawer" aria-label="Confined Witty Terminal Drawer">
              <div style="display:flex;justify-content:space-between;align-items:center;">
                <strong>Witty Terminal Drawer</strong>
                <span style="font-size:0.75rem;color:#94a3b8;">${esc(state.terminalEngine)}</span>
              </div>
              <div class="terminal-log">${esc(state.terminalLog.join("\n"))}</div>
              <form class="terminal-input-row" id="terminal-form">
                <input id="terminal-input" aria-label="Terminal command" placeholder="Type 'help', 'status', 'kernels', 'mcp-tools', or 'templates'..." />
                <button class="btn btn-sm btn-primary" type="submit">Send</button>
              </form>
            </section>`
          : ""
      }
      ${renderCommandPalette()}
    </div>
  `;

  wireEvents();
}

function wireEvents(): void {
  document.getElementById("top-run-dirty")?.addEventListener("click", () => void handleRunNotebook(true));
  document.getElementById("top-palette")?.addEventListener("click", () => {
    state.paletteOpen = !state.paletteOpen;
    state.paletteQuery = "";
    render();
    document.getElementById("palette-input")?.focus();
  });
  document.getElementById("top-terminal")?.addEventListener("click", () => {
    state.terminalOpen = !state.terminalOpen;
    render();
  });
  document.getElementById("btn-refresh-all")?.addEventListener("click", () => void refreshAll());
  document.getElementById("theme-select")?.addEventListener("change", (ev) => {
    applyTheme((ev.target as HTMLSelectElement).value as ThemeSetting);
  });

  document.querySelectorAll<HTMLElement>("[data-switch-tab]").forEach((el) => {
    el.addEventListener("click", () => {
      state.tab = el.dataset.switchTab as TabId;
      render();
    });
  });

  document.querySelectorAll<HTMLElement>("[data-load-template]").forEach((el) => {
    el.addEventListener("click", () => {
      const id = el.dataset.loadTemplate;
      if (id) void handleLoadTemplate(id);
    });
  });

  document.getElementById("btn-pipe-add-node")?.addEventListener("click", () => {
    if (!state.pipeline) return;
    const id = (document.getElementById("pipe-node-id") as HTMLInputElement)?.value.trim() || `node_${state.pipeline.nodes.length + 1}`;
    const label = (document.getElementById("pipe-node-label") as HTMLInputElement)?.value.trim() || id;
    const kernel = (document.getElementById("pipe-node-kernel") as HTMLSelectElement)?.value || "vsl.stats_summary";
    const parent = (document.getElementById("pipe-node-parent") as HTMLSelectElement)?.value || "";
    const kInfo = state.kernels.find((k) => k.id === kernel);
    state.pipeline.nodes.push({
      id,
      label,
      domain: kInfo?.domain ?? "studio",
      kernel,
      x: 60 + state.pipeline.nodes.length * 40,
      y: 60,
      params: {},
      source: "",
      status: "dirty",
    });
    if (parent) {
      state.pipeline.edges.push({
        id: `e_${parent}_${id}`,
        from_node: parent,
        from_port: "out",
        to_node: id,
        to_port: "in",
      });
    }
    setStatus(`Added pipeline node '${id}' (${kernel}).`);
  });

  document.getElementById("btn-pipe-run")?.addEventListener("click", () => void handleRunPipeline());
  document.getElementById("btn-pipe-run-top")?.addEventListener("click", () => void handleRunPipeline());
  document.getElementById("btn-pipe-to-nb")?.addEventListener("click", () => void handleConvertPipelineToNotebook());
  document.getElementById("btn-pipe-sync-nb")?.addEventListener("click", async () => {
    state.pipeline = await getPipeline();
    setStatus("Synced Visual Pipeline from active Reactive Notebook.");
  });

  document.getElementById("btn-run-dirty")?.addEventListener("click", () => void handleRunNotebook(true));
  document.getElementById("btn-run-all")?.addEventListener("click", () => void handleRunNotebook(false));

  document.getElementById("btn-add-cell")?.addEventListener("click", async () => {
    try {
      const id = (document.getElementById("cell-id") as HTMLInputElement)?.value.trim() || `cell_${Date.now() % 10000}`;
      const title = (document.getElementById("cell-title") as HTMLInputElement)?.value.trim() || id;
      const kernel = (document.getElementById("cell-kernel") as HTMLSelectElement)?.value || "vsl.stats_summary";
      const depsRaw = (document.getElementById("cell-deps") as HTMLInputElement)?.value.trim() || "";
      const source = (document.getElementById("cell-source") as HTMLTextAreaElement)?.value || "";
      const deps = depsRaw ? depsRaw.split(",").map((s) => s.trim()).filter(Boolean) : [];
      state.notebook = await addCell({
        id,
        title,
        kind: "",
        kernel,
        depends_on: deps,
        params: {},
        source,
      });
      state.pipeline = await getPipeline();
      setStatus(`Added cell '${id}' (${kernel}). Click Run Dirty to execute.`);
    } catch (err) {
      setStatus(`Add cell failed: ${String(err)}`, true);
    }
  });

  document.querySelectorAll<HTMLElement>("[data-copy-cell]").forEach((el) => {
    el.addEventListener("click", async () => {
      const cid = el.dataset.copyCell;
      const cell = state.notebook?.cells.find((c) => c.id === cid);
      if (!cell) return;
      const ok = await copyTextSafe(cell.output.svg || cell.output.json_payload || cell.output.text);
      setStatus(ok ? `Copied output of '${cid}' to clipboard.` : `Clipboard unavailable for '${cid}'.`);
    });
  });

  document.querySelectorAll<HTMLElement>("[data-mark-dirty]").forEach((el) => {
    el.addEventListener("click", async () => {
      const cid = el.dataset.markDirty;
      const cell = state.notebook?.cells.find((c) => c.id === cid);
      if (!cell) return;
      try {
        await updateCell(cell.id, cell.params, cell.source);
        await handleRunNotebook(true);
      } catch (err) {
        setStatus(`Re-evaluate failed: ${String(err)}`, true);
      }
    });
  });

  document.getElementById("btn-export-ipynb")?.addEventListener("click", async () => {
    try {
      state.exportPreview = await exportIpynb();
      await copyTextSafe(state.exportPreview);
      setStatus("Exported Jupyter .ipynb (nbformat v4.5) and copied to clipboard.");
    } catch (err) {
      setStatus(`Export .ipynb failed: ${String(err)}`, true);
    }
  });

  document.getElementById("btn-export-static")?.addEventListener("click", async () => {
    try {
      const b = await exportStaticBundle(state.notebook?.title ?? "");
      state.exportPreview = b.html_fragment;
      setStatus(`Exported zero-execution static HTML bundle (sha256: ${b.bundle_sha256.slice(0, 12)}...).`);
    } catch (err) {
      setStatus(`Static export failed: ${String(err)}`, true);
    }
  });

  document.getElementById("btn-export-pdf")?.addEventListener("click", async () => {
    try {
      await exportPrintReport(state.notebook?.title ?? "");
      const msg = await printOrExportPdfSafe();
      setStatus(msg);
    } catch (err) {
      setStatus(`PDF export failed: ${String(err)}`, true);
    }
  });

  document.getElementById("btn-save-ws")?.addEventListener("click", async () => {
    const name = state.notebook?.id ?? "studio-session";
    try {
      await saveWorkspace(name);
      state.workspaces = await listWorkspaces();
      setStatus(`Saved workspace '${name}' via Vulpi storage.`);
    } catch (err) {
      setStatus(`Save workspace failed: ${String(err)}`, true);
    }
  });

  document.querySelectorAll<HTMLElement>("[data-load-ws]").forEach((el) => {
    el.addEventListener("click", async () => {
      const name = el.dataset.loadWs;
      if (!name) return;
      try {
        state.notebook = await loadWorkspace(name);
        state.pipeline = await getPipeline();
        setStatus(`Loaded workspace '${name}' (re-validated under SandboxPolicy).`);
      } catch (err) {
        setStatus(`Load workspace failed: ${String(err)}`, true);
      }
    });
  });

  document.getElementById("btn-clear-exp")?.addEventListener("click", async () => {
    await clearExperiments();
    state.experiments = await listExperiments();
    setStatus("Cleared Experiment Tracker runs.");
  });

  document.getElementById("mcp-tool-select")?.addEventListener("change", (ev) => {
    state.selectedMcpTool = (ev.target as HTMLSelectElement).value;
    render();
  });
  document.getElementById("mcp-tool-args")?.addEventListener("input", (ev) => {
    state.mcpArgsJson = (ev.target as HTMLTextAreaElement).value;
  });
  document.getElementById("btn-mcp-run")?.addEventListener("click", () => void handleCallMcpTool());

  document.querySelectorAll<HTMLElement>("[data-mcp-view]").forEach((el) => {
    el.addEventListener("click", () => {
      const slug = el.dataset.mcpView;
      if (slug) void handleSelectMcpView(slug);
    });
  });

  document.getElementById("terminal-form")?.addEventListener("submit", (ev) => {
    ev.preventDefault();
    const inp = document.getElementById("terminal-input") as HTMLInputElement | null;
    if (inp) {
      handleTerminalCommand(inp.value);
      inp.value = "";
    }
  });

  document.getElementById("palette-backdrop")?.addEventListener("click", (ev) => {
    if (ev.target === ev.currentTarget) {
      state.paletteOpen = false;
      render();
    }
  });
  document.getElementById("palette-input")?.addEventListener("input", (ev) => {
    state.paletteQuery = (ev.target as HTMLInputElement).value;
    render();
    const el = document.getElementById("palette-input") as HTMLInputElement | null;
    if (el) {
      el.focus();
      el.setSelectionRange(el.value.length, el.value.length);
    }
  });
  document.querySelectorAll<HTMLElement>("[data-palette-action]").forEach((el) => {
    el.addEventListener("click", () => {
      const act = el.dataset.paletteAction ?? "";
      state.paletteOpen = false;
      if (act.startsWith("tab:")) {
        state.tab = act.slice(4) as TabId;
        render();
      } else if (act === "run:dirty") {
        void handleRunNotebook(true);
      } else if (act === "run:all") {
        void handleRunNotebook(false);
      } else if (act === "toggle:terminal") {
        state.terminalOpen = !state.terminalOpen;
        render();
      } else if (act.startsWith("theme:")) {
        applyTheme(act.slice(6) as ThemeSetting);
      } else if (act.startsWith("tpl:")) {
        void handleLoadTemplate(act.slice(4));
      }
    });
  });

  // Expose import helper for tests or drag-and-drop hooks.
  (window as unknown as { __studioImportIpynb?: typeof importIpynb }).__studioImportIpynb = importIpynb;
}

window.addEventListener("keydown", (ev) => {
  if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "k") {
    ev.preventDefault();
    state.paletteOpen = !state.paletteOpen;
    state.paletteQuery = "";
    render();
    document.getElementById("palette-input")?.focus();
  } else if (ev.key === "Escape" && state.paletteOpen) {
    state.paletteOpen = false;
    render();
  }
});

onNotebookUpdated((nb) => {
  state.notebook = nb;
  render();
});

render();
void refreshAll();
