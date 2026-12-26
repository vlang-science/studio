import {
  invoke,
  isBridgeAvailable,
  listen,
  type Unsubscribe,
} from "./vulpi_bridge";

export interface SandboxSummary {
  allow_shell: boolean;
  allow_network: boolean;
  allow_arbitrary_codegen: boolean;
  max_cells: number;
  max_output_bytes: number;
  timeout_ms: number;
}

export interface StudioHealth {
  status: string;
  version?: string;
  app_id: string;
  vulpi_version?: string;
  kernel_count: number;
  mcp_tool_count?: number;
  mcp_ui_count?: number;
  template_count?: number;
  sql_enabled?: boolean;
  wired_plugins?: string[];
  sandbox: SandboxSummary;
}

export interface KernelDescriptor {
  id: string;
  domain: string;
  description: string;
}

export interface CellOutput {
  mime: string;
  text: string;
  json_payload: string;
  svg: string;
  metrics: Record<string, number>;
  exec_ms: number;
  byte_len: number;
  digest_sha256: string;
}

export interface NotebookCell {
  id: string;
  title: string;
  kind: string;
  kernel: string;
  depends_on: string[];
  params: Record<string, string>;
  source: string;
  status: "dirty" | "executed" | "failed";
  output: CellOutput;
  version: number;
}

export interface Notebook {
  id: string;
  schema_version: string;
  title: string;
  description: string;
  policy: SandboxSummary;
  cells: NotebookCell[];
  metadata: Record<string, string>;
}

export interface ExecutionSummary {
  executed_cells: string[];
  skipped_cells: string[];
  total_ms: number;
}

export interface RunNotebookResult {
  summary: ExecutionSummary;
  notebook: Notebook;
}

export interface StaticBundle {
  vnb_json: string;
  html_fragment: string;
  manifest_json: string;
  bundle_sha256: string;
}

export interface AddCellRequest {
  id: string;
  title: string;
  kind: string;
  kernel: string;
  depends_on: string[];
  params: Record<string, string>;
  source: string;
}

export interface PortSpec {
  name: string;
  data_type: string;
}

export interface PipelineNode {
  id: string;
  label: string;
  domain: string;
  kernel: string;
  x: number;
  y: number;
  inputs?: PortSpec[];
  outputs?: PortSpec[];
  params: Record<string, string>;
  source: string;
  status: string;
  output?: CellOutput;
}

export interface PipelineEdge {
  id: string;
  from_node: string;
  from_port?: string;
  to_node: string;
  to_port?: string;
}

export interface VisualPipeline {
  id: string;
  title: string;
  description: string;
  nodes: PipelineNode[];
  edges: PipelineEdge[];
}

export interface PipelineExecutionResult {
  order: string[];
  summary: ExecutionSummary;
  pipeline: VisualPipeline;
}

export interface WorkflowTemplate {
  id: string;
  domain: string;
  title: string;
  description: string;
  ui_uri: string;
  pipeline: VisualPipeline;
}

export interface ExperimentRun {
  id: string;
  notebook_id: string;
  notebook_title: string;
  executed_count: number;
  skipped_count: number;
  total_ms: number;
  timestamp_utc: string;
  metrics_json: string;
}

export interface McpToolInfo {
  name: string;
  title: string;
  description: string;
  ui_uri: string;
  input_schema: Record<string, unknown>;
}

export interface McpUiViewSpec {
  slug: string;
  uri: string;
  name: string;
  title: string;
  description: string;
  file_name: string;
}

export interface McpCallResponse {
  tool: string;
  ui_uri: string;
  result: string;
}

export interface SecurityStatus {
  require_sandbox: boolean;
  freeze_prototype: boolean;
  bridge_main_frame_only: boolean;
  deep_link_scheme: string;
  file_associations: string[];
  wired_plugins: string[];
  windows: {
    main_commands: number;
    inspector_commands: number;
    mcp_app_commands: number;
  };
  sandbox: SandboxSummary;
}

function parseJsonResult<T>(raw: unknown): T {
  if (typeof raw === "string") {
    return JSON.parse(raw) as T;
  }
  return raw as T;
}

async function httpJson<T>(
  path: string,
  method: "GET" | "POST" = "GET",
  body?: unknown
): Promise<T> {
  const init: RequestInit = {
    method,
    headers: {
      "Content-Type": "application/json",
    },
  };
  if (body !== undefined && method === "POST") {
    init.body = typeof body === "string" ? body : JSON.stringify(body);
  }
  const resp = await fetch(path, init);
  const text = await resp.text();
  if (!resp.ok) {
    throw new Error(text || `HTTP ${resp.status}`);
  }
  return JSON.parse(text) as T;
}

async function callStudio<T>(
  ipcCommand: string,
  ipcPayload: unknown,
  httpPath: string,
  httpMethod: "GET" | "POST" = "GET",
  httpBody?: unknown,
  timeoutMs = 15000
): Promise<T> {
  if (isBridgeAvailable()) {
    const raw = await invoke<unknown>(ipcCommand, ipcPayload, { timeoutMs });
    return parseJsonResult<T>(raw);
  }
  return httpJson<T>(httpPath, httpMethod, httpBody ?? ipcPayload);
}

export async function getHealth(): Promise<StudioHealth> {
  return callStudio<StudioHealth>("studio.health", "", "/health", "GET");
}

export async function listKernels(): Promise<KernelDescriptor[]> {
  return callStudio<KernelDescriptor[]>("studio.kernels.list", "", "/api/kernels", "GET");
}

export async function listTemplates(): Promise<WorkflowTemplate[]> {
  return callStudio<WorkflowTemplate[]>("studio.templates.list", "", "/api/templates", "GET");
}

export async function loadTemplate(templateId: string): Promise<RunNotebookResult> {
  return callStudio<RunNotebookResult>(
    "studio.templates.load",
    { template_id: templateId },
    "/api/templates/load",
    "POST",
    { template_id: templateId },
    30000
  );
}

export async function getNotebook(): Promise<Notebook> {
  return callStudio<Notebook>("studio.notebook.get", "", "/api/notebook", "GET");
}

export async function loadNotebook(vnbJson: string): Promise<Notebook> {
  const res = await callStudio<{ notebook: Notebook }>(
    "studio.notebook.load",
    { vnb_json: vnbJson },
    "/api/notebook/load",
    "POST",
    { vnb_json: vnbJson }
  );
  return res.notebook;
}

export async function addCell(req: AddCellRequest): Promise<Notebook> {
  const res = await callStudio<{ notebook: Notebook }>(
    "studio.notebook.add_cell",
    req,
    "/api/notebook/add-cell",
    "POST",
    req
  );
  return res.notebook;
}

export async function updateCell(
  id: string,
  params: Record<string, string>,
  source: string
): Promise<Notebook> {
  const res = await callStudio<{ notebook: Notebook }>(
    "studio.notebook.update_cell",
    { id, params, source },
    "/api/notebook/update-cell",
    "POST",
    { id, params, source }
  );
  return res.notebook;
}

export async function runNotebook(onlyDirty: boolean, parallel = true): Promise<RunNotebookResult> {
  return callStudio<RunNotebookResult>(
    "studio.notebook.run",
    { only_dirty: onlyDirty, parallel },
    "/api/notebook/run",
    "POST",
    { only_dirty: onlyDirty, parallel },
    30000
  );
}

export async function exportStaticBundle(embedTitle = ""): Promise<StaticBundle> {
  return callStudio<StaticBundle>(
    "studio.notebook.export_bundle",
    { embed_title: embedTitle, include_svg_previews: true },
    "/api/notebook/export-bundle",
    "GET",
    undefined,
    30000
  );
}

export async function exportPrintReport(embedTitle = ""): Promise<string> {
  if (isBridgeAvailable()) {
    const raw = await invoke<unknown>(
      "studio.notebook.export_report",
      { embed_title: embedTitle, include_svg_previews: true },
      { timeoutMs: 30000 }
    );
    const parsed = parseJsonResult<{ html: string }>(raw);
    return parsed.html;
  }
  const resp = await fetch("/api/notebook/export-report");
  return resp.text();
}

export async function exportIpynb(): Promise<string> {
  if (isBridgeAvailable()) {
    const raw = await invoke<unknown>("studio.notebook.export_ipynb", "", { timeoutMs: 15000 });
    return typeof raw === "string" ? raw : JSON.stringify(raw, null, 2);
  }
  const resp = await fetch("/api/notebook/export-ipynb");
  return resp.text();
}

export async function importIpynb(ipynbJson: string): Promise<Notebook> {
  const res = await callStudio<{ notebook: Notebook }>(
    "studio.notebook.import_ipynb",
    { ipynb_json: ipynbJson },
    "/api/notebook/import-ipynb",
    "POST",
    { ipynb_json: ipynbJson }
  );
  return res.notebook;
}

export async function getPipeline(): Promise<VisualPipeline> {
  return callStudio<VisualPipeline>("studio.pipeline.get", "", "/api/pipeline", "GET");
}

export async function runPipeline(pipeline: VisualPipeline): Promise<PipelineExecutionResult> {
  return callStudio<PipelineExecutionResult>(
    "studio.pipeline.run",
    pipeline,
    "/api/pipeline/run",
    "POST",
    pipeline,
    30000
  );
}

export async function pipelineToNotebook(pipeline: VisualPipeline): Promise<Notebook> {
  const res = await callStudio<{ notebook: Notebook }>(
    "studio.pipeline.to_notebook",
    pipeline,
    "/api/pipeline/to-notebook",
    "POST",
    pipeline
  );
  return res.notebook;
}

export async function listExperiments(): Promise<ExperimentRun[]> {
  return callStudio<ExperimentRun[]>("studio.experiments.list", "", "/api/experiments", "GET");
}

export async function clearExperiments(): Promise<void> {
  if (isBridgeAvailable()) {
    await invoke<unknown>("studio.experiments.clear", "", { timeoutMs: 5000 });
  }
}

export async function listMcpTools(): Promise<McpToolInfo[]> {
  return callStudio<McpToolInfo[]>("studio.mcp.list_tools", "", "/api/mcp/tools", "GET");
}

export async function callMcpTool(name: string, argsJson: string): Promise<McpCallResponse> {
  return callStudio<McpCallResponse>(
    "studio.mcp.call_tool",
    { name, arguments: argsJson },
    "/api/mcp/call",
    "POST",
    { name, arguments: argsJson },
    30000
  );
}

export async function listMcpUi(): Promise<McpUiViewSpec[]> {
  return callStudio<McpUiViewSpec[]>("studio.mcp.list_ui", "", "/api/mcp/ui", "GET");
}

export async function readMcpUi(slug: string): Promise<{ slug: string; csp: string; html: string }> {
  if (isBridgeAvailable()) {
    const raw = await invoke<unknown>("studio.mcp.read_ui", { slug }, { timeoutMs: 10000 });
    return parseJsonResult<{ slug: string; csp: string; html: string }>(raw);
  }
  const resp = await fetch(`/api/mcp/ui/${encodeURIComponent(slug)}`);
  const html = await resp.text();
  return { slug, csp: "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'", html };
}

export async function getMcpServerCard(): Promise<string> {
  if (isBridgeAvailable()) {
    const raw = await invoke<unknown>("studio.mcp.server_card", "", { timeoutMs: 5000 });
    return typeof raw === "string" ? raw : JSON.stringify(raw, null, 2);
  }
  const resp = await fetch("/.well-known/mcp/server-card.json");
  return resp.text();
}

export async function getSecurityStatus(): Promise<SecurityStatus> {
  if (isBridgeAvailable()) {
    const raw = await invoke<unknown>("studio.security.status", "", { timeoutMs: 5000 });
    return parseJsonResult<SecurityStatus>(raw);
  }
  const h = await getHealth();
  return {
    require_sandbox: true,
    freeze_prototype: true,
    bridge_main_frame_only: true,
    deep_link_scheme: "vlang-studio",
    file_associations: [".vnb.json", ".ipynb", ".csv", ".parquet", ".arrow", ".gguf"],
    wired_plugins: h.wired_plugins ?? ["loopback-http-mode"],
    windows: { main_commands: 0, inspector_commands: 0, mcp_app_commands: 0 },
    sandbox: h.sandbox,
  };
}

export async function saveWorkspace(name: string): Promise<{ ok: boolean; name: string }> {
  if (!isBridgeAvailable()) {
    throw new Error("Persistent desktop workspaces require Vulpi Desktop mode.");
  }
  const raw = await invoke<unknown>("studio.workspace.save", { name }, { timeoutMs: 10000 });
  return parseJsonResult<{ ok: boolean; name: string }>(raw);
}

export async function loadWorkspace(name: string): Promise<Notebook> {
  if (!isBridgeAvailable()) {
    throw new Error("Persistent desktop workspaces require Vulpi Desktop mode.");
  }
  const raw = await invoke<unknown>("studio.workspace.load", { name }, { timeoutMs: 10000 });
  const res = parseJsonResult<{ notebook: Notebook }>(raw);
  return res.notebook;
}

export async function listWorkspaces(): Promise<string[]> {
  if (!isBridgeAvailable()) {
    return [];
  }
  const raw = await invoke<unknown>("studio.workspace.list", "", { timeoutMs: 5000 });
  return parseJsonResult<string[]>(raw);
}

export async function getTerminalEngineInfo(): Promise<string> {
  if (!isBridgeAvailable()) {
    return JSON.stringify({ backend: "browser-bounded-console", witty_vt: false });
  }
  try {
    const raw = await invoke<unknown>("terminal.engine_info", "{}", { timeoutMs: 5000 });
    return typeof raw === "string" ? raw : JSON.stringify(raw);
  } catch (err) {
    return JSON.stringify({ backend: "confined-disabled", error: String(err) });
  }
}

export function onNotebookUpdated(handler: (nb: Notebook) => void): Unsubscribe {
  return listen<string>("studio:notebook_updated", (payload) => {
    try {
      const nb = parseJsonResult<Notebook>(payload);
      handler(nb);
    } catch {
      // Ignore malformed event payloads
    }
  });
}
