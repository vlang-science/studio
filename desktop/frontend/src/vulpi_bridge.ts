import {
  invoke as vulpiInvoke,
  isBridgeAvailable as vulpiIsBridgeAvailable,
  listen as vulpiListen,
  VulpiError,
  type InvokeOptions,
  type Unsubscribe,
  type VulpiHandler,
} from "@vulpi-apps/api";
import { clipboard } from "@vulpi-apps/plugin-clipboard";
import { printing } from "@vulpi-apps/plugin-printing";

export { VulpiError, type InvokeOptions, type Unsubscribe, type VulpiHandler };

export function isBridgeAvailable(): boolean {
  return vulpiIsBridgeAvailable();
}

export async function invoke<T = unknown>(
  command: string,
  args?: unknown,
  options?: InvokeOptions
): Promise<T> {
  return (await vulpiInvoke<T>(command, args ?? "", options)) as T;
}

export function listen<TPayload = string>(
  event: string,
  handler: VulpiHandler<TPayload>
): Unsubscribe {
  if (!vulpiIsBridgeAvailable()) {
    return () => undefined;
  }
  return vulpiListen<TPayload>(event, handler);
}

export async function copyTextSafe(text: string): Promise<boolean> {
  if (vulpiIsBridgeAvailable()) {
    try {
      await clipboard.writeText(text);
      return true;
    } catch {
      // Fallback below
    }
  }
  if (typeof navigator !== "undefined" && navigator.clipboard?.writeText) {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {
      return false;
    }
  }
  return false;
}

export async function printOrExportPdfSafe(): Promise<string> {
  if (vulpiIsBridgeAvailable()) {
    try {
      const res = await printing.exportPdf({ window: "main", pageSize: "A4" });
      if (res.path) {
        return `Exported PDF via Vulpi printing: ${res.path}`;
      }
      return "Triggered native Vulpi PDF export.";
    } catch {
      try {
        await printing.print({ window: "main" });
        return "Opened native Vulpi print dialog.";
      } catch {
        // Fallback to window.print
      }
    }
  }
  if (typeof window !== "undefined" && typeof window.print === "function") {
    window.print();
    return "Opened browser print / Save as PDF dialog.";
  }
  return "Print export unavailable in headless environment.";
}
