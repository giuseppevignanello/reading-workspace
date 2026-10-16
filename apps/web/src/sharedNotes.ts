import type { Note, SourceReference } from "./types";

const signature = (r: SourceReference) =>
  JSON.stringify([
    r.title,
    r.original_url ?? null,
    r.content_hash ?? null,
    r.quoted_text ?? null,
    r.locator_json?.passage_id ?? null,
    r.locator_json?.start ?? null,
    r.locator_json?.end ?? null,
  ]);
export function attachedNote(ref: SourceReference, notes: Note[]) {
  if (ref.historical_only) return undefined;
  const matches = notes.filter(
    (n) =>
      n.metadata_json?.kind !== "draft" &&
      (ref.note_key
        ? n.metadata_json?.note_key === ref.note_key
        : n.document_id &&
          n.body === ref.note_body &&
          n.metadata_json?.source_reference &&
          signature(n.metadata_json.source_reference) === signature(ref)),
  );
  return matches.length === 1 ? matches[0] : undefined;
}
export function draftAuthoredBody(note: Note) {
  let body = note.body;
  for (const ref of note.metadata_json?.references ?? []) {
    if (ref.note_key && !ref.legacy_embedded) continue;
    const block =
      `${ref.quoted_text ?? ""}\n${ref.note_body}\n— ${ref.title}`.trim();
    const at = body.lastIndexOf(block);
    if (at >= 0) body = body.slice(0, at) + body.slice(at + block.length);
  }
  return body.trim();
}
