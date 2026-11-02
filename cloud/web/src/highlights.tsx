import type { Highlight } from "./types";
export function renderHighlights(
  text: string,
  highlights: Highlight[],
  search?: { start: number; end: number },
) {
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
  // Split at every boundary so search and saved highlights can overlap without
  // duplicating characters or changing selection/source offsets.
  const boundaries = new Set([0, chars.length]);
  for (const h of valid) {
    boundaries.add(h.locator_json.start);
    boundaries.add(h.locator_json.end);
  }
  if (
    search &&
    search.start >= 0 &&
    search.end <= chars.length &&
    search.end > search.start
  ) {
    boundaries.add(search.start);
    boundaries.add(search.end);
  } else search = undefined;
  const sorted = [...boundaries].sort((a, b) => a - b);
  return sorted.slice(0, -1).map((start, i) => {
    const end = sorted[i + 1];
    const value = chars.slice(start, end).join("");
    const saved = valid.find(
      (h) => h.locator_json.start < end && h.locator_json.end > start,
    );
    const found = search && search.start < end && search.end > start;
    return found || saved ? (
      <mark className={found ? "search-match" : saved!.color} key={start}>
        {value}
      </mark>
    ) : (
      value
    );
  });
}
