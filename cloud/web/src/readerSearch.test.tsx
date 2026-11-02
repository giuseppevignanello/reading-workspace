import { describe, expect, it } from "vitest";
import { render } from "@testing-library/react";
import { findOccurrences, findLibraryOccurrences } from "./readerSearch";
import { renderHighlights } from "./highlights";

describe("transient reader search", () => {
  it("uses literal case-insensitive matching and source code points", () => {
    const passages = [{ id: "p", type: "p", text: "😀 CAFÉ [a.b] café" }];
    expect(findOccurrences(passages, "café")).toEqual([
      { passageId: "p", start: 2, end: 6 },
      { passageId: "p", start: 13, end: 17 },
    ]);
    expect(findOccurrences(passages, "[a.b]")).toHaveLength(1);
    expect(findOccurrences(passages, " ")).toEqual([]);
    expect(findOccurrences(passages, "absent")).toEqual([]);
    expect(findOccurrences(passages, "😀")).toEqual([
      { passageId: "p", start: 0, end: 1 },
    ]);
    expect(findLibraryOccurrences(passages, "CAFÉ missing")[0].start).toBe(2);
  });
  it("composes overlapping search and saved highlights without changing text", () => {
    const saved = [
      {
        id: 1,
        document_id: 7,
        selected_text: "café source",
        color: "yellow",
        version: 1,
        locator_json: {
          passage_id: "p",
          start: 2,
          end: 13,
          content_hash: "hash",
        },
      },
    ];
    const { container, rerender } = render(
      <p>{renderHighlights("😀 café source", saved, { start: 2, end: 6 })}</p>,
    );
    expect(container.textContent).toBe("😀 café source");
    expect(container.querySelector(".search-match")?.textContent).toBe("café");
    expect(container.querySelector(".yellow")?.textContent).toBe(" source");
    rerender(<p>{renderHighlights("😀 café source", saved)}</p>);
    expect(container.querySelector(".search-match")).toBeNull();
    expect(container.querySelector(".yellow")?.textContent).toBe("café source");
    expect(saved[0].selected_text).toBe("café source");
  });
});
