import type { Highlight } from "./types";
export function renderHighlights(text: string, highlights: Highlight[]) {
  const chars = [...text];
  const valid = highlights
    .filter(
      (h) =>
        h.locator_json.start >= 0 &&
        h.locator_json.end <= chars.length &&
        chars.slice(h.locator_json.start, h.locator_json.end).join("") ===
          h.selected_text,
    )
    .sort((a, b) => a.locator_json.start - b.locator_json.start);
  let cursor = 0;
  const out: React.ReactNode[] = [];
  for (const h of valid) {
    if (h.locator_json.start < cursor) continue;
    out.push(chars.slice(cursor, h.locator_json.start).join(""));
    out.push(
      <mark className={h.color} key={h.id}>
        {chars.slice(h.locator_json.start, h.locator_json.end).join("")}
      </mark>,
    );
    cursor = h.locator_json.end;
  }
  out.push(chars.slice(cursor).join(""));
  return out;
}
