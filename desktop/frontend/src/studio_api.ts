import { invoke, listen, type Unsubscribe } from "./vulpi_bridge";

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
  app_id: string;
  kernel_count: number;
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

function parseJsonResult<T>(raw: unknown): T {
  if (typeof raw === "string") {
    return JSON.parse(raw) as T;
  }
  return raw as T;
}

export async function getHealth(): Promise<StudioHealth> {
  const raw = await invoke<unknown>("studio.health", "", { timeoutMs: 5000 });
  return parseJsonResult<StudioHealth>(raw);
}

export async function listKernels(): Promise<KernelDescriptor[]> {
  const raw = await invoke<unknown>("studio.kernels.list", "", { timeoutMs: 5000 });
  return parseJsonResult<KernelDescriptor[]>(raw);
}

export async function getNotebook(): Promise<Notebook> {
  const raw = await invoke<unknown>("studio.notebook.get", "", { timeoutMs: 5000 });
  return parseJsonResult<Notebook>(raw);
}

export async function loadNotebook(vnbJson: string): Promise<Notebook> {
  const raw = await invoke<unknown>(
    "studio.notebook.load",
    { vnb_json: vnbJson },
    { timeoutMs: 10000 }
  );
  const res = parseJsonResult<{ notebook: Notebook }>(raw);
  return res.notebook;
}

export async function addCell(req: AddCellRequest): Promise<Notebook> {
  const raw = await invoke<unknown>("studio.notebook.add_cell", req, { timeoutMs: 10000 });
  const res = parseJsonResult<{ notebook: Notebook }>(raw);
  return res.notebook;
}

export async function updateCell(
  id: string,
  params: Record<string, string>,
  source: string
): Promise<Notebook> {
  const raw = await invoke<unknown>(
    "studio.notebook.update_cell",
    { id, params, source },
    { timeoutMs: 10000 }
  );
  const res = parseJsonResult<{ notebook: Notebook }>(raw);
  return res.notebook;
}

export async function runNotebook(onlyDirty: boolean): Promise<RunNotebookResult> {
  const raw = await invoke<unknown>(
    "studio.notebook.run",
    { only_dirty: onlyDirty },
    { timeoutMs: 30000 }
  );
  return parseJsonResult<RunNotebookResult>(raw);
}

export async function exportStaticBundle(embedTitle = ""): Promise<StaticBundle> {
  const raw = await invoke<unknown>(
    "studio.notebook.export_bundle",
    { embed_title: embedTitle, include_svg_previews: true },
    { timeoutMs: 30000 }
  );
  return parseJsonResult<StaticBundle>(raw);
}

export async function saveWorkspace(name: string): Promise<{ ok: boolean; name: string }> {
  const raw = await invoke<unknown>("studio.workspace.save", { name }, { timeoutMs: 10000 });
  return parseJsonResult<{ ok: boolean; name: string }>(raw);
}

export async function loadWorkspace(name: string): Promise<Notebook> {
  const raw = await invoke<unknown>("studio.workspace.load", { name }, { timeoutMs: 10000 });
  const res = parseJsonResult<{ notebook: Notebook }>(raw);
  return res.notebook;
}

export async function listWorkspaces(): Promise<string[]> {
  const raw = await invoke<unknown>("studio.workspace.list", "", { timeoutMs: 5000 });
  return parseJsonResult<string[]>(raw);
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
