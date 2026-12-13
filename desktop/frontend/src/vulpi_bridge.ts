export type VulpiHandler<TPayload = unknown> = (payload: TPayload) => void;
export type Unsubscribe = () => void;

export interface InvokeOptions {
  timeoutMs?: number;
  signal?: AbortSignal;
  requestId?: string;
}

export interface VulpiBridge {
  invoke(command: string, args?: unknown, options?: InvokeOptions): Promise<unknown>;
  cancel?(id: string): boolean | Promise<boolean>;
  listen?(event: string, handler: VulpiHandler): Unsubscribe | Promise<Unsubscribe>;
  emit?(event: string, payload?: unknown): Promise<void> | void;
}

interface AnyGlobal {
  window?: { __vulpi__?: VulpiBridge };
  __vulpi__?: VulpiBridge;
}

export class VulpiError extends Error {
  readonly code: string;

  constructor(code: string, message: string) {
    super(message);
    this.name = "VulpiError";
    this.code = code;
  }
}

function resolveBridge(): VulpiBridge | undefined {
  const g = globalThis as unknown as AnyGlobal;
  return g.window?.__vulpi__ ?? g.__vulpi__;
}

export function isBridgeAvailable(): boolean {
  const b = resolveBridge();
  return Boolean(b && typeof b.invoke === "function");
}

export function getBridge(): VulpiBridge {
  const bridge = resolveBridge();
  if (!bridge || typeof bridge.invoke !== "function") {
    throw new VulpiError(
      "bridge_unavailable",
      "Vulpi bridge unavailable: window.__vulpi__ is not present. Launch inside Vlang Science Studio Desktop."
    );
  }
  return bridge;
}

export async function invoke<T = string>(
  command: string,
  args?: unknown,
  options?: InvokeOptions
): Promise<T> {
  if (!command) {
    throw new VulpiError("invalid_argument", "invoke: command must be non-empty");
  }
  const bridge = getBridge();
  return (await bridge.invoke(command, args ?? "", options)) as T;
}

export function listen<TPayload = string>(
  event: string,
  handler: VulpiHandler<TPayload>
): Unsubscribe {
  const bridge = getBridge();
  if (typeof bridge.listen !== "function") {
    throw new VulpiError("bridge_unavailable", "Vulpi bridge does not support listen()");
  }
  let cleanup: Unsubscribe | undefined;
  let cancelled = false;
  const res = bridge.listen(event, (payload) => {
    if (!cancelled) {
      handler(payload as TPayload);
    }
  });
  if (res instanceof Promise) {
    res.then(
      (fn) => {
        if (cancelled) fn();
        else cleanup = fn;
      },
      () => undefined
    );
  } else {
    cleanup = res;
  }
  return () => {
    cancelled = true;
    cleanup?.();
  };
}
