export type Theme = "light" | "dark" | "paper";
export type Checkpoint = { passage_id: string; fraction: number };
export function readPreference(key: string): string | null {
  try {
    return window.localStorage.getItem(key);
  } catch {
    return null;
  }
}
export function writePreference(key: string, value: string | null) {
  if (value === null) window.localStorage.removeItem(key);
  else window.localStorage.setItem(key, value);
}
export function savedTheme(): Theme {
  const saved = readPreference("reading.theme");
  return saved === "dark" || saved === "light" ? saved : "paper";
}
export function readCheckpoint(key: string): Checkpoint | null {
  try {
    const saved = JSON.parse(readPreference(key) ?? "null");
    if (!saved || typeof saved.passage_id !== "string") return null;
    return {
      passage_id: saved.passage_id,
      fraction:
        typeof saved.fraction === "number" && Number.isFinite(saved.fraction)
          ? Math.max(0, Math.min(1, saved.fraction))
          : 0,
    };
  } catch {
    return null;
  }
}
