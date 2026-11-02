import type { Document, Passage } from "./types";

export type SearchOccurrence = {
  passageId: string;
  start: number;
  end: number;
};

/** Literal matching; persisted locators use code points, never JS UTF-16. */
export function findOccurrences(
  passages: Passage[],
  query: string,
): SearchOccurrence[] {
  const needle = query.trim();
  if (!needle) return [];
  const escaped = needle.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const pattern = new RegExp(escaped, "giu");
  return passages.flatMap((p) =>
    [...p.text.matchAll(pattern)].map((match) => ({
      passageId: p.id,
      start: [...p.text.slice(0, match.index)].length,
      end: [...p.text.slice(0, match.index + match[0].length)].length,
    })),
  );
}

/** Library search can return token/stem matches without a literal phrase. */
export function findLibraryOccurrences(passages: Passage[], query: string) {
  const exact = findOccurrences(passages, query);
  if (exact.length) return exact;
  for (const token of query.match(/[\p{L}\p{N}]+/gu) ?? []) {
    const matches = findOccurrences(passages, token);
    if (matches.length) return matches;
  }
  return [];
}

/** A note-only match can still reveal its exact quoted source reference. */
export function initialOccurrences(
  document: Pick<
    Document,
    "passages" | "open_search_query" | "open_search_locator"
  >,
) {
  const matches = findLibraryOccurrences(
    document.passages ?? [],
    document.open_search_query ?? "",
  );
  if (matches.length) return matches;
  const locator = document.open_search_locator;
  const passage = document.passages?.find((p) => p.id === locator?.passage_id);
  if (
    locator &&
    passage &&
    locator.start >= 0 &&
    locator.end > locator.start &&
    locator.end <= [...passage.text].length
  )
    return [{ passageId: passage.id, start: locator.start, end: locator.end }];
  return [];
}
