import { StrictMode } from "react";
import { fillRich, selectRich } from "./test-editor";
import { describe, it, expect, vi, afterEach } from "vitest";
import {
  render,
  act,
  screen,
  fireEvent,
  waitFor,
  within,
} from "@testing-library/react";
import App from "./App";
import { renderHighlights } from "./highlights";
import type { Document, Highlight, Note } from "./types";
function workspaceFixture(
  initialHighlights: Highlight[] = [],
  initialNotes: Note[] = [],
  sourceOverrides: Partial<Document> = {},
  failFirstAppend = false,
) {
  const source = {
    id: 7,
    title: "Research source",
    type: "text",
    extraction_status: "ready",
    reading_status: "unread",
    archived: false,
    version: 1,
    content_hash: "hash",
    captured_at: "2026-10-15",
    passages: [{ id: "p0", type: "p", text: "😀 café source" }],
    ...sourceOverrides,
  };
  let highlights = initialHighlights;
  let notes = initialNotes;
  let nextNoteId = 100;
  const fetchMock = vi.fn(async (url: string, init?: RequestInit) => {
    const path = String(url),
      method = init?.method || "GET";
    if (path.includes("csrf-cookie"))
      return new Response(null, { status: 204 });
    if (path.endsWith("/me"))
      return new Response(
        JSON.stringify({
          id: 1,
          name: "Reader",
          entitlement: { active: true, ends_at: "2099-01-01T00:00:00Z" },
        }),
      );
    if (path.endsWith("/documents/7/progress"))
      return new Response(JSON.stringify({ version: 0, progress_value: 0 }));
    if (path.endsWith("/documents/7"))
      return new Response(JSON.stringify(source));
    if (path.includes("/search?q="))
      return new Response(
        JSON.stringify({ documents: [source], notes, highlights }),
      );
    if (path.includes("/documents?"))
      return new Response(JSON.stringify({ data: [source], last_page: 1 }));
    if (path.match(/highlights\/\d+$/) && method === "DELETE") {
      highlights = highlights.filter((h) => !path.endsWith("/" + h.id));
      return new Response(null, { status: 204 });
    }
    if (path.endsWith("/highlights"))
      return new Response(JSON.stringify(highlights));
    if (path.endsWith("/notes") && method === "POST") {
      const payload = JSON.parse(init?.body as string);
      const saved = {
        ...payload,
        id: nextNoteId++,
        version: 1,
        metadata_json:
          payload.kind === "draft"
            ? { kind: "draft", references: [] }
            : payload.locator_json
              ? {
                  source_reference: {
                    title: source.title,
                    content_hash: source.content_hash,
                    quoted_text: payload.selected_text,
                    locator_json: payload.locator_json,
                  },
                }
              : {},
      };
      notes = [...notes, saved];
      return new Response(JSON.stringify(saved), { status: 201 });
    }
    if (path.match(/notes\/\d+\/duplicate$/) && method === "POST") {
      const payload = JSON.parse(init?.body as string);
      const original = notes.find(
        (n) => n.id === Number(path.split("/").at(-2)),
      )!;
      const copy = {
        ...original,
        id: nextNoteId++,
        version: 1,
        metadata_json: {
          ...original.metadata_json,
          note_key: "copy-" + nextNoteId,
        },
      };
      notes = [...notes, copy].map((n) =>
        n.id !== payload.draft_id
          ? n
          : {
              ...n,
              version: n.version + 1,
              metadata_json: {
                ...n.metadata_json,
                references: n.metadata_json!.references!.map((ref, i) =>
                  i === payload.reference_index
                    ? { ...ref, note_key: copy.metadata_json.note_key }
                    : ref,
                ),
              },
            },
      );
      return new Response(JSON.stringify({ note: copy }), { status: 201 });
    }
    if (path.match(/notes\/\d+\/entries$/) && method === "POST") {
      if (failFirstAppend) {
        failFirstAppend = false;
        return new Response(JSON.stringify({ message: "Copy unavailable" }), {
          status: 503,
        });
      }
      const payload = JSON.parse(init?.body as string);
      const id = Number(path.split("/").at(-2));
      const draft = notes.find((n) => n.id === id)!;
      const sourceNote = notes.find((n) => n.id === payload.note_id)!;
      if (draft.version !== payload.version)
        return new Response(JSON.stringify({ message: "Conflict" }), {
          status: 409,
        });
      const saved = {
        ...draft,
        metadata_json: {
          ...draft.metadata_json,
          references: [
            ...(draft.metadata_json?.references ?? []),
            {
              ...sourceNote.metadata_json?.source_reference,
              title:
                sourceNote.metadata_json?.source_reference?.title ??
                source.title,
              note_body: sourceNote.body,
              note_key: sourceNote.metadata_json?.note_key,
            },
          ],
        },
        version: draft.version + 1,
      };
      notes = notes.map((n) => (n.id === id ? saved : n));
      return new Response(JSON.stringify(saved));
    }
    if (path.match(/notes\/\d+$/) && method === "DELETE") {
      notes = notes.filter((n) => !path.endsWith("/" + n.id));
      return new Response(null, { status: 204 });
    }
    if (path.match(/notes\/\d+$/) && method === "PATCH") {
      const payload = JSON.parse(init?.body as string);
      const current = notes.find((n) => path.endsWith("/" + n.id))!;
      if (current.version !== payload.version)
        return new Response(JSON.stringify({ message: "Conflict" }), {
          status: 409,
        });
      const saved = { ...current, ...payload, version: current.version + 1 };
      notes = notes.map((n) => (n.id === saved.id ? saved : n));
      return new Response(JSON.stringify(saved));
    }
    if (path.endsWith("/notes")) return new Response(JSON.stringify(notes));
    return new Response("[]");
  });
  vi.stubGlobal("fetch", fetchMock);
  return fetchMock;
}
function selectPassage(element: Element) {
  const range = document.createRange();
  const mark = element.querySelector("mark");
  if (mark) range.selectNodeContents(mark);
  else {
    range.setStart(element.firstChild!, 3);
    range.setEnd(element.firstChild!, 7);
  }
  window.getSelection()!.removeAllRanges();
  window.getSelection()!.addRange(range);
  fireEvent.mouseUp(element);
}
afterEach(() => {
  vi.unstubAllGlobals();
  window.history.replaceState(null, "", "/");
});
describe("Quolivra", () => {
  it("opens a general search result at the marked phrase and supports reader match navigation", async () => {
    const fetchMock = workspaceFixture([], [], {
      passages: [
        { id: "p0", type: "p", text: "Opening paragraph." },
        { id: "p1", type: "p", text: "😀 A CAFÉ phrase and café phrase." },
      ],
    });
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: "⌕ Search" }));
    fireEvent.change(
      await screen.findByRole("textbox", { name: "Search saved sources" }),
      {
        target: { value: "café phrase" },
      },
    );
    fireEvent.click(screen.getByRole("button", { name: "Search" }));
    await waitFor(() =>
      expect(
        fetchMock.mock.calls.some(([url]) =>
          String(url).includes("/search?q="),
        ),
      ).toBe(true),
    );
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    const input = await screen.findByRole("textbox", {
      name: "Search this text",
    });
    await waitFor(() =>
      expect(document.querySelector("mark.search-match")).toHaveTextContent(
        "CAFÉ phrase",
      ),
    );
    expect(document.getElementById("p1")?.textContent).toBe(
      "😀 A CAFÉ phrase and café phrase.",
    );
    fireEvent.click(screen.getByRole("button", { name: "Next match" }));
    expect(document.querySelector("mark.search-match")).toHaveTextContent(
      "café phrase",
    );
    fireEvent.click(screen.getByRole("button", { name: "Previous match" }));
    expect(document.querySelector("mark.search-match")).toHaveTextContent(
      "CAFÉ phrase",
    );
    fireEvent.change(input, { target: { value: "missing" } });
    expect(screen.getByText("No occurrences found.")).toBeInTheDocument();
    expect(document.querySelector("mark.search-match")).toBeNull();
    fireEvent.change(input, { target: { value: "café" } });
    expect(document.querySelector("mark.search-match")).toHaveTextContent(
      "CAFÉ",
    );
    fireEvent.click(screen.getByRole("button", { name: "Clear search" }));
    expect(document.querySelector("mark.search-match")).toBeNull();
    expect(
      fetchMock.mock.calls.filter(
        ([, init]) => init?.method && init.method !== "GET",
      ),
    ).toHaveLength(0);
  });

  it("opens a matching note at its exact quoted source range when the query exists only in the note", async () => {
    const note = {
      id: 11,
      document_id: 7,
      body: "a reflection",
      version: 1,
      metadata_json: {
        source_reference: {
          title: "Research source",
          quoted_text: "café",
          locator_json: {
            passage_id: "p0",
            start: 2,
            end: 6,
            content_hash: "hash",
          },
        },
      },
    };
    workspaceFixture([], [note]);
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: "⌕ Search" }));
    fireEvent.change(
      await screen.findByRole("textbox", { name: "Search saved sources" }),
      { target: { value: "reflection" } },
    );
    fireEvent.click(screen.getByRole("button", { name: "Search" }));
    fireEvent.click(
      await screen.findByRole("button", { name: "Open matching source" }),
    );
    await waitFor(() =>
      expect(document.querySelector("mark.search-match")).toHaveTextContent(
        "café",
      ),
    );
    fireEvent.click(screen.getByRole("button", { name: "Clear search" }));
    expect(document.querySelector("mark.search-match")).toBeNull();
  });

  it("keeps a newly searched occurrence visible when saved progress arrives late", async () => {
    const fetchMock = workspaceFixture([], [], {
      passages: [
        { id: "p0", type: "p", text: "Opening paragraph." },
        { id: "p1", type: "p", text: "The target phrase." },
      ],
    });
    const originalFetch = fetchMock.getMockImplementation()!;
    let release!: () => void;
    const gate = new Promise<void>((resolve) => {
      release = resolve;
    });
    fetchMock.mockImplementation(async (url, init) => {
      if (String(url).endsWith("/documents/7/progress")) {
        await gate;
        return new Response(
          JSON.stringify({
            version: 0,
            progress_value: 0,
            position_data_json: { passage_id: "p0" },
          }),
        );
      }
      return originalFetch(url, init);
    });
    const scrolled = vi.spyOn(Element.prototype, "scrollIntoView");
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    fireEvent.change(
      await screen.findByRole("textbox", { name: "Search this text" }),
      { target: { value: "target phrase" } },
    );
    expect(document.querySelector(".search-match")).toHaveTextContent(
      "target phrase",
    );
    const callsBeforeProgress = scrolled.mock.calls.length;
    await act(async () => {
      release();
      await gate;
    });
    expect(scrolled.mock.calls.length).toBe(callsBeforeProgress);
    scrolled.mockRestore();
  });

  it("home prioritizes reading and links to search, library and documents", async () => {
    workspaceFixture(
      [],
      [{ id: 12, title: "An idea", body: "A saved reflection", version: 1 }],
      { reading_status: "reading" },
    );
    render(<App />);
    await screen.findByRole("heading", { name: "Your reading space" });
    const resume = await screen.findByRole("region", {
      name: "Continue reading",
    });
    expect(
      within(resume).getByRole("button", { name: /Research source/ }),
    ).toBeInTheDocument();
    expect(
      screen.queryByText("Read. Reflect. Connect."),
    ).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "View documents →" }));
    expect(
      await screen.findByRole("heading", { name: "Documents" }),
    ).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: /Home$/ }));
    fireEvent.click(
      await screen.findByRole("button", { name: "View library →" }),
    );
    expect(
      await screen.findByRole("heading", { name: "All items" }),
    ).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: /Home$/ }));
    fireEvent.click(await screen.findByRole("button", { name: "⌕ Search" }));
    expect(
      await screen.findByRole("textbox", { name: "Search saved sources" }),
    ).toBeInTheDocument();
  });
  it("confirms note deletion in the document editor and retains historical attachments", async () => {
    const confirm = vi.fn().mockReturnValue(false);
    vi.stubGlobal("confirm", confirm);
    const fetchMock = workspaceFixture(
      [],
      [
        {
          id: 9,
          document_id: 7,
          body: "Delete this thought",
          version: 1,
          metadata_json: { note_key: "shared" },
        },
        {
          id: 10,
          body: "Authored prose",
          title: "My writing",
          version: 1,
          metadata_json: {
            kind: "draft",
            references: [
              {
                title: "Source",
                note_key: "shared",
                note_body: "Saved historical thought",
              },
            ],
          },
        },
      ],
    );
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: /Documents/ }));
    await screen.findAllByText("Delete this thought");
    const card = screen
      .getByRole("heading", { name: "Passage note" })
      .closest(".note-card")!;
    fireEvent.click(
      within(card as HTMLElement).getByRole("button", { name: "Edit" }),
    );
    const form = screen
      .getByRole("textbox", { name: "Note text" })
      .closest("form")!;
    fillRich(
      within(form).getByRole("textbox", { name: "Note text" }),
      "Unsaved buffer",
    );
    fireEvent.click(within(form).getByRole("button", { name: "Delete note" }));
    expect(confirm).toHaveBeenCalledWith(
      expect.stringContaining("historical copy"),
    );
    expect(
      fetchMock.mock.calls.some(([, init]) => init?.method === "DELETE"),
    ).toBe(false);
    expect(
      screen.getByRole("textbox", { name: "Note text" }),
    ).toHaveTextContent("Unsaved buffer");
    confirm.mockReturnValue(true);
    fireEvent.click(within(form).getByRole("button", { name: "Delete note" }));
    await waitFor(() =>
      expect(
        screen.queryByRole("textbox", { name: "Note text" }),
      ).not.toBeInTheDocument(),
    );
    expect(screen.queryByText("Delete this thought")).not.toBeInTheDocument();
    expect(screen.getByText("Saved historical thought")).toBeInTheDocument();
    expect(screen.getByText("Authored prose")).toBeInTheDocument();
    expect(screen.getByText(/Historical copy/)).toBeInTheDocument();
    expect(
      fetchMock.mock.calls.filter(([, init]) => init?.method === "DELETE"),
    ).toHaveLength(1);
  });

  it("keeps the reader note and unsaved buffer when deletion fails, and resets after retry", async () => {
    vi.stubGlobal("confirm", vi.fn().mockReturnValue(true));
    const baseFetch = workspaceFixture(
      [],
      [
        {
          id: 9,
          document_id: 7,
          body: "My source thought",
          version: 1,
          metadata_json: {
            source_reference: {
              title: "Source",
              locator_json: { passage_id: "p0", start: 3, end: 7 },
            },
          },
        },
      ],
    );
    let fail = true;
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string, init?: RequestInit) => {
        if (
          fail &&
          String(url).endsWith("/notes/9") &&
          init?.method === "DELETE"
        ) {
          fail = false;
          return new Response(
            JSON.stringify({ message: "Deletion unavailable" }),
            { status: 503 },
          );
        }
        return baseFetch(url, init);
      }),
    );
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    fireEvent.click(
      await screen.findByRole("button", { name: "Notes here (1) or add note" }),
    );
    fireEvent.click(
      await screen.findByRole("button", {
        name: "Edit note: My source thought",
      }),
    );
    fillRich(
      screen.getByRole("textbox", { name: "Source note" }),
      "Retain unsaved text",
    );
    fireEvent.click(screen.getAllByRole("button", { name: "Delete note" })[0]);
    await screen.findAllByText("Deletion unavailable");
    expect(
      screen.getByRole("textbox", { name: "Source note" }),
    ).toHaveTextContent("Retain unsaved text");
    expect(
      screen.getByRole("button", { name: "Edit note: My source thought" }),
    ).toBeInTheDocument();
    fireEvent.click(screen.getAllByRole("button", { name: "Delete note" })[0]);
    await waitFor(() =>
      expect(
        screen.queryByRole("button", { name: "Edit note: My source thought" }),
      ).not.toBeInTheDocument(),
    );
    expect(
      screen.getByRole("textbox", { name: "Source note" }),
    ).not.toHaveTextContent("Retain unsaved text");
  });

  it("shows note-only documents and reveals original text only through See reference", async () => {
    const original =
      "A private original passage that must not be copied into documents";
    workspaceFixture(
      [],
      [
        {
          id: 9,
          document_id: 7,
          body: "My note only",
          version: 1,
          metadata_json: {
            note_key: "shared",
            source_reference: {
              title: "Research source",
              quoted_text: original,
              locator_json: { passage_id: "p0", start: 0, end: 5 },
            },
          },
        },
        {
          id: 20,
          title: "New writing",
          body: "",
          version: 2,
          metadata_json: {
            kind: "draft",
            references: [
              {
                title: "Research source",
                note_key: "shared",
                note_body: "My note only",
              },
            ],
          },
        },
      ],
    );
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: /Documents/ }));
    expect(screen.queryByText(original)).not.toBeInTheDocument();
    await screen.findByRole("heading", { name: "New writing" });
    const documentCard = within(
      screen
        .getByRole("heading", { name: "New writing" })
        .closest(".note-card") as HTMLElement,
    );
    expect(documentCard.getByText("My note only")).toBeInTheDocument();
    fireEvent.click(
      documentCard.getByRole("button", { name: "See reference" }),
    );
    expect(documentCard.getByText(original)).toBeInTheDocument();
    fireEvent.click(
      documentCard.getByRole("button", { name: "See reference" }),
    );
    expect(screen.queryByText(original)).not.toBeInTheDocument();
    fireEvent.click(documentCard.getByRole("button", { name: "Edit note" }));
    expect(screen.queryByText(original)).not.toBeInTheDocument();
    const form = screen
      .getByRole("textbox", { name: "Note text" })
      .closest("form")!;
    fireEvent.click(
      within(form).getByRole("button", { name: "See reference" }),
    );
    expect(within(form).getByText(original)).toBeInTheDocument();
  });

  it("edits shared note content globally and duplicates only the selected document attachment", async () => {
    const reference = {
      title: "Research source",
      note_key: "shared",
      note_body: "Original thought",
    };
    workspaceFixture(
      [],
      [
        {
          id: 9,
          document_id: 7,
          body: "Original thought",
          version: 1,
          metadata_json: {
            note_key: "shared",
            source_reference: { title: "Research source" },
          },
        },
        {
          id: 20,
          title: "First document",
          body: "Authored introduction",
          version: 2,
          metadata_json: { kind: "draft", references: [reference] },
        },
        {
          id: 21,
          title: "Second document",
          body: "",
          version: 2,
          metadata_json: { kind: "draft", references: [reference] },
        },
      ],
    );
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: /Documents/ }));
    await screen.findByRole("heading", { name: "First document" });
    const card = (name: string) =>
      within(
        screen
          .getByRole("heading", { name })
          .closest(".note-card") as HTMLElement,
      );
    fireEvent.click(
      card("First document").getByRole("button", { name: "Edit note" }),
    );
    expect(
      screen.queryByRole("textbox", { name: "Document title" }),
    ).not.toBeInTheDocument();
    fillRich(
      screen.getByRole("textbox", { name: "Note text" }),
      "Shared update",
    );
    fireEvent.click(screen.getByRole("button", { name: "Save edit" }));
    await waitFor(() =>
      expect(
        card("Second document").getByText("Shared update"),
      ).toBeInTheDocument(),
    );
    expect(
      card("First document").getByText("Shared update"),
    ).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Close editor" }));
    fireEvent.click(
      card("First document").getByRole("button", {
        name: "Duplicate for this document",
      }),
    );
    await screen.findByRole("textbox", { name: "Note text" });
    fillRich(
      screen.getByRole("textbox", { name: "Note text" }),
      "Independent update",
    );
    fireEvent.click(screen.getByRole("button", { name: "Save edit" }));
    await waitFor(() =>
      expect(
        card("First document").getByText("Independent update"),
      ).toBeInTheDocument(),
    );
    expect(
      card("Second document").getByText("Shared update"),
    ).toBeInTheDocument();
    expect(
      card("First document").getByText("Authored introduction"),
    ).toBeInTheDocument();
  });

  it("preserves heading hierarchy and exact PDF passage text and locators", async () => {
    const text = "First line\nSecond line  with spacing";
    workspaceFixture([], [], {
      type: "pdf",
      passages: [
        { id: "title", type: "h1", text: "Document heading" },
        { id: "subtitle", type: "h2", text: "Document subtitle" },
        { id: "section", type: "h3", text: "Section heading" },
        { id: "page2", type: "p", page: 2, text },
        { id: "quote", type: "blockquote", text: "A quotation" },
      ],
    });
    const { container } = render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    expect(
      await screen.findByRole("heading", { name: "Research source", level: 1 }),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("heading", { name: "Document heading", level: 2 }),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("heading", { name: "Document subtitle", level: 3 }),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("heading", { name: "Section heading", level: 4 }),
    ).toBeInTheDocument();
    expect(screen.getByText("Page 2")).toBeInTheDocument();
    expect(container.querySelector('[data-passage="page2"]')?.textContent).toBe(
      text,
    );
    expect(container.querySelector("#quote blockquote")?.textContent).toBe(
      "A quotation",
    );
    expect(container.querySelector("iframe")).toHaveAttribute(
      "src",
      "/api/v1/documents/7/file#view=FitH",
    );
    expect(
      screen.getByRole("link", { name: /Open PDF in a full window/ }),
    ).toHaveAttribute("href", "/api/v1/documents/7/file");
    expect(
      screen.getByRole("heading", { name: "Extracted text" }),
    ).toBeInTheDocument();
  });

  it("reselecting a highlight removes all exact duplicates without posting another", async () => {
    const h = {
      id: 1,
      document_id: 7,
      selected_text: "café",
      color: "yellow",
      version: 1,
      locator_json: {
        passage_id: "p0",
        start: 2,
        end: 6,
        content_hash: "hash",
      },
    };
    const fetchMock = workspaceFixture([h, { ...h, id: 2 }]);
    const { container } = render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    await screen.findByRole("button", { name: "Add note here" });
    selectPassage(container.querySelector("[data-passage]")!);
    fireEvent.click(
      await screen.findByRole("button", { name: "Remove highlight" }),
    );
    await waitFor(() => expect(container.querySelector("mark")).toBeNull());
    expect(
      fetchMock.mock.calls.filter(
        ([url, init]) =>
          String(url).includes("highlights/") && init?.method === "DELETE",
      ),
    ).toHaveLength(2);
    expect(
      fetchMock.mock.calls.some(([, init]) => init?.method === "POST"),
    ).toBe(false);
  });

  it("creates passage notes with Unicode source offsets and no standalone note action", async () => {
    const fetchMock = workspaceFixture();
    const { container } = render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    await screen.findByRole("button", { name: "Add note here" });
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
    selectPassage(container.querySelector("[data-passage]")!);
    fireEvent.click(screen.getByRole("button", { name: "Add passage note" }));
    expect(screen.getByRole("button", { name: "Save note" })).toBeDisabled();
    fillRich(screen.getByLabelText("Source note"), "Future quotation");
    const input = screen.getByLabelText("Source note");
    selectRich(input, 0, 6);
    fireEvent.click(screen.getByRole("button", { name: "Bold" }));
    fireEvent.click(screen.getByRole("button", { name: "Save note" }));
    await waitFor(() =>
      expect(
        fetchMock.mock.calls.some(
          ([url, init]) =>
            String(url).endsWith("/notes") && init?.method === "POST",
        ),
      ).toBe(true),
    );
    const call = fetchMock.mock.calls.find(
      ([url, init]) =>
        String(url).endsWith("/notes") && init?.method === "POST",
    )!;
    expect(JSON.parse(call[1]!.body as string)).toMatchObject({
      body: "**Future** quotation",
      document_id: 7,
      selected_text: "café",
      locator_json: { passage_id: "p0", start: 2, end: 6 },
    });
    expect(
      screen.queryByRole("button", { name: "Create note" }),
    ).not.toBeInTheDocument();
    expect(
      screen.queryByRole("button", { name: /Inbox/ }),
    ).not.toBeInTheDocument();
  });

  it("opens a quiet floating editor, keeps unsaved text and anchors a note to the visible passage", async () => {
    const fetchMock = workspaceFixture();
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    const fab = await screen.findByRole("button", { name: "Add note here" });
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
    fireEvent.click(fab);
    fillRich(screen.getByLabelText("Source note"), "A thought here");
    fireEvent.click(screen.getByRole("button", { name: "Close editor" }));
    fireEvent.click(fab);
    expect(screen.getByLabelText("Source note")).toHaveTextContent(
      "A thought here",
    );
    fireEvent.click(screen.getByRole("button", { name: "Save note" }));
    await waitFor(() =>
      expect(
        fetchMock.mock.calls.some(
          ([url, init]) =>
            String(url).endsWith("/notes") && init?.method === "POST",
        ),
      ).toBe(true),
    );
    const call = fetchMock.mock.calls.find(
      ([url, init]) =>
        String(url).endsWith("/notes") && init?.method === "POST",
    )!;
    expect(JSON.parse(call[1]!.body as string)).toMatchObject({
      document_id: 7,
      selected_text: "😀 café source",
      locator_json: { passage_id: "p0", start: 0, end: 13 },
    });
  });

  it("navigates note checkpoints and edits the source note with optimistic versions", async () => {
    const scroll = vi.fn();
    Element.prototype.scrollIntoView = scroll;
    const fetchMock = workspaceFixture(
      [],
      [
        {
          id: 9,
          document_id: 7,
          body: "Remember this",
          version: 3,
          metadata_json: {
            source_reference: {
              title: "Research source",
              locator_json: { passage_id: "p1", start: 0, end: 4 },
            },
          },
        },
      ],
      {
        passages: [
          { id: "p0", type: "p", text: "Start" },
          { id: "p1", type: "p", text: "Text" },
        ],
      },
    );
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    fireEvent.click(
      await screen.findByRole("button", { name: "Notes at passage 2" }),
    );
    expect(scroll).toHaveBeenCalled();
    fireEvent.click(
      screen.getByRole("button", { name: "Notes here (1) or add note" }),
    );
    fireEvent.click(
      screen.getByRole("button", { name: "Edit note: Remember this" }),
    );
    fillRich(screen.getByLabelText("Source note"), "Updated thought");
    fireEvent.click(screen.getByRole("button", { name: "Save note" }));
    await waitFor(() =>
      expect(
        fetchMock.mock.calls.some(
          ([url, init]) =>
            String(url).endsWith("/notes/9") && init?.method === "PATCH",
        ),
      ).toBe(true),
    );
    const patch = fetchMock.mock.calls.find(
      ([url, init]) =>
        String(url).endsWith("/notes/9") && init?.method === "PATCH",
    )!;
    expect(JSON.parse(patch[1]!.body as string)).toEqual({
      body: "Updated thought",
      version: 3,
    });
    await waitFor(() =>
      expect(screen.getByRole("button", { name: "Save note" })).toBeEnabled(),
    );
    fillRich(screen.getByLabelText("Source note"), "Updated again");
    fireEvent.click(screen.getByRole("button", { name: "Save note" }));
    await waitFor(() =>
      expect(
        fetchMock.mock.calls.filter(([, init]) => init?.method === "PATCH"),
      ).toHaveLength(2),
    );
    const patches = fetchMock.mock.calls.filter(
      ([, init]) => init?.method === "PATCH",
    );
    expect(JSON.parse(patches[1][1]!.body as string).version).toBe(4);
  });

  it("copies a saved note to multiple documents from its reader editor", async () => {
    const fetchMock = workspaceFixture(
      [],
      [
        {
          id: 9,
          document_id: 7,
          body: "Keep in source notebook",
          version: 2,
          metadata_json: {
            source_reference: {
              title: "Research source",
              locator_json: { passage_id: "p0", start: 0, end: 1 },
            },
          },
        },
        {
          id: 20,
          title: "First article",
          body: "",
          version: 4,
          metadata_json: { kind: "draft" },
        },
        {
          id: 21,
          title: "Second article",
          body: "",
          version: 1,
          metadata_json: { kind: "draft" },
        },
      ],
    );
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    fireEvent.click(
      await screen.findByRole("button", { name: "Notes here (1) or add note" }),
    );
    fireEvent.click(
      screen.getByRole("button", {
        name: "Edit note: Keep in source notebook",
      }),
    );
    for (const id of [20, 21]) {
      fireEvent.change(screen.getByLabelText("Destination draft"), {
        target: { value: String(id) },
      });
      fireEvent.click(screen.getByRole("button", { name: "Add to draft" }));
      await waitFor(() =>
        expect(
          fetchMock.mock.calls.some(([url]) =>
            String(url).endsWith(`/notes/${id}/entries`),
          ),
        ).toBe(true),
      );
      await waitFor(() =>
        expect(
          screen.getByRole("button", { name: "Add to draft" }),
        ).toBeEnabled(),
      );
    }
    const entries = fetchMock.mock.calls.filter(([url]) =>
      String(url).endsWith("/entries"),
    );
    expect(entries.map(([, init]) => JSON.parse(init!.body as string))).toEqual(
      [
        { version: 4, note_id: 9 },
        { version: 1, note_id: 9 },
      ],
    );
    expect(
      screen.getByRole("heading", { name: "Research source — notes" }),
    ).toBeInTheDocument();
    expect(screen.getByLabelText("Source note")).toHaveTextContent(
      "Keep in source notebook",
    );
    expect(
      fetchMock.mock.calls.some(([, init]) => init?.method === "DELETE"),
    ).toBe(false);
  });

  it("opens a blank note after saving, and requires explicit editing at the checkpoint", async () => {
    const fetchMock = workspaceFixture();
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    fireEvent.click(
      await screen.findByRole("button", { name: "Add note here" }),
    );
    fillRich(screen.getByLabelText("Source note"), "First thought");
    fireEvent.click(screen.getByRole("button", { name: "Save note" }));
    await waitFor(() =>
      expect(screen.getByRole("button", { name: "Save note" })).toBeEnabled(),
    );
    await screen.findByRole("button", { name: "Edit note: First thought" });
    fireEvent.click(screen.getByRole("button", { name: "Close editor" }));
    fireEvent.click(
      screen.getByRole("button", { name: "Notes here (1) or add note" }),
    );
    expect(screen.getByLabelText("Source note")).toHaveTextContent("");
    fireEvent.click(
      screen.getByRole("button", { name: "Edit note: First thought" }),
    );
    expect(screen.getByLabelText("Source note")).toHaveTextContent(
      "First thought",
    );
    expect(screen.getByRole("button", { name: "Undo" })).toBeDisabled();
    expect(
      fetchMock.mock.calls.filter(
        ([url, init]) =>
          String(url).endsWith("/notes") && init?.method === "POST",
      ),
    ).toHaveLength(1);
  });
  it("saves a new note and creates its destination without moving it out of the source notebook", async () => {
    const fetchMock = workspaceFixture();
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    fireEvent.click(
      await screen.findByRole("button", { name: "Add note here" }),
    );
    fillRich(screen.getByLabelText("Source note"), "Idea for new document");
    fireEvent.change(screen.getByLabelText("Destination draft"), {
      target: { value: "new" },
    });
    fireEvent.change(screen.getByLabelText("New document title"), {
      target: { value: "Research draft" },
    });
    fireEvent.click(
      screen.getByRole("button", { name: "Create document and add note" }),
    );
    await screen.findByText("Added to document");
    const creates = fetchMock.mock.calls.filter(
      ([url, init]) =>
        String(url).endsWith("/notes") && init?.method === "POST",
    );
    expect(
      creates.map(([, init]) => JSON.parse(init!.body as string)),
    ).toMatchObject([
      { body: "Idea for new document", document_id: 7 },
      { body: "", kind: "draft", title: "Research draft" },
    ]);
    const entry = fetchMock.mock.calls.find(([url]) =>
      String(url).endsWith("/notes/101/entries"),
    )!;
    expect(JSON.parse(entry[1]!.body as string)).toEqual({
      version: 1,
      note_id: 100,
    });
    expect(
      screen.getByRole("button", { name: "Edit note: Idea for new document" }),
    ).toBeInTheDocument();
  });
  it("shows notes only in source notebooks and follows the note locator instead of the saved bookmark", async () => {
    const scroll = vi.fn();
    Element.prototype.scrollIntoView = scroll;
    workspaceFixture(
      [],
      [
        {
          id: 9,
          document_id: 7,
          body: "Only my note",
          version: 1,
          metadata_json: {
            source_reference: {
              title: "Research source",
              quoted_text: "A very long source quotation that must stay hidden",
              locator_json: { passage_id: "p1", start: 0, end: 4 },
            },
          },
        },
      ],
      {
        passages: [
          { id: "p0", type: "p", text: "Before" },
          { id: "p1", type: "p", text: "Target" },
        ],
      },
    );
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: /Documents/ }));
    await screen.findByText("Only my note");
    expect(
      screen.queryByText(/A very long source quotation/),
    ).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "See reference" }));
    fireEvent.click(screen.getByRole("button", { name: "Go to passage" }));
    await screen.findByText("Target");
    await waitFor(() => expect(scroll).toHaveBeenCalled());
  });

  it("retains unsaved notes at their own passage when the floating button moves elsewhere", async () => {
    workspaceFixture([], [], {
      passages: [
        { id: "p0", type: "p", text: "First" },
        { id: "p1", type: "p", text: "Second" },
      ],
    });
    render(<App />);
    fireEvent.click(
      await screen.findByRole("button", { name: /^Research source/ }),
    );
    fireEvent.click(
      await screen.findByRole("button", { name: "Add note here" }),
    );
    fillRich(screen.getByLabelText("Source note"), "Unsaved here");
    fireEvent.click(screen.getByRole("button", { name: "Close editor" }));
    fireEvent.change(screen.getByLabelText("Reading position"), {
      target: { value: "1" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Add note here" }));
    expect(screen.getByLabelText("Source note")).toHaveTextContent("");
    fireEvent.click(screen.getByRole("button", { name: "Close editor" }));
    fireEvent.change(screen.getByLabelText("Reading position"), {
      target: { value: "0" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Add note here" }));
    expect(screen.getByLabelText("Source note")).toHaveTextContent(
      "Unsaved here",
    );
  });
  it("retains the created destination after an append error and retries without another document", async () => {
    const fetchMock = workspaceFixture(
      [],
      [{ id: 9, document_id: 7, body: "Retry this", version: 1 }],
      {},
      true,
    );
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: /Documents/ }));
    fireEvent.change(await screen.findByLabelText("Destination draft"), {
      target: { value: "new" },
    });
    fireEvent.change(screen.getByLabelText("New document title"), {
      target: { value: "Destination" },
    });
    fireEvent.click(
      screen.getByRole("button", { name: "Create document and add note" }),
    );
    await screen.findByText("Copy unavailable");
    expect(screen.getByLabelText("Destination draft")).toHaveValue("100");
    fireEvent.click(screen.getByRole("button", { name: "Add to draft" }));
    await screen.findByText("Added to document");
    expect(
      fetchMock.mock.calls.filter(
        ([url, init]) =>
          String(url).endsWith("/notes") && init?.method === "POST",
      ),
    ).toHaveLength(1);
  });

  it("creates an empty draft and supports repeated saves with the latest version", async () => {
    const fetchMock = workspaceFixture();
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: /Documents/ }));
    fireEvent.click(
      screen.getByRole("button", { name: "Create empty document" }),
    );
    const editor = await screen.findByLabelText("Document text");
    expect(editor).toHaveTextContent("");
    fillRich(editor, "Article introduction");
    fireEvent.click(screen.getByRole("button", { name: "Save edit" }));
    await waitFor(() =>
      expect(
        fetchMock.mock.calls.filter(([, init]) => init?.method === "PATCH"),
      ).toHaveLength(1),
    );
    await screen.findByText("Article introduction", { selector: "p" });
    fillRich(editor, "Completed article");
    fireEvent.click(screen.getByRole("button", { name: "Save edit" }));
    await screen.findByText("Completed article", { selector: "p" });
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
    const patches = fetchMock.mock.calls.filter(
      ([, init]) => init?.method === "PATCH",
    );
    expect(
      patches.map(([, init]) => JSON.parse(init!.body as string).version),
    ).toEqual([1, 2]);
  });

  it("copies a source note to the chosen draft with its current version", async () => {
    const fetchMock = workspaceFixture(
      [],
      [
        {
          id: 1,
          document_id: 7,
          body: "Future quotation",
          version: 1,
          metadata_json: {
            source_reference: { title: "Research source", quoted_text: "café" },
          },
        },
        {
          id: 2,
          body: "Introduction",
          title: "Future article",
          version: 3,
          metadata_json: { kind: "draft", references: [] },
        },
      ],
    );
    render(<App />);
    fireEvent.click(await screen.findByRole("button", { name: /Documents/ }));
    fireEvent.change(await screen.findByLabelText("Destination draft"), {
      target: { value: "2" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Add to draft" }));
    await waitFor(() =>
      expect(
        fetchMock.mock.calls.some(([url]) =>
          String(url).endsWith("/notes/2/entries"),
        ),
      ).toBe(true),
    );
    const call = fetchMock.mock.calls.find(([url]) =>
      String(url).endsWith("/notes/2/entries"),
    )!;
    expect(JSON.parse(call[1]!.body as string)).toEqual({
      version: 3,
      note_id: 1,
    });
    expect(screen.getAllByText("Future quotation")).toHaveLength(2);
  });

  it("keeps the sign-in screen when authentication fails", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(
        async (url: string) =>
          new Response(
            url.includes("csrf-cookie")
              ? null
              : JSON.stringify(
                  url.includes("auth/login")
                    ? { message: "Invalid email or password." }
                    : { message: "Unauthenticated" },
                ),
            { status: url.includes("csrf-cookie") ? 204 : 401 },
          ),
      ),
    );
    render(<App />);
    await screen.findByRole("heading", { name: "Welcome back" });
    fireEvent.change(screen.getByLabelText("Email"), {
      target: { value: "reader@example.com" },
    });
    fireEvent.change(screen.getByLabelText("Password"), {
      target: { value: "bad" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Sign in" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Invalid email or password.",
    );
    expect(screen.queryByText("YOUR WORKSPACE")).not.toBeInTheDocument();
  });
  it("confirms a queued capture without needing readable content", async () => {
    const documents: unknown[] = [];
    const fetchMock = vi.fn(async (url: string, init?: RequestInit) => {
      const path = String(url);
      if (path.includes("csrf-cookie"))
        return new Response(null, { status: 204 });
      if (path.endsWith("/me"))
        return new Response(
          JSON.stringify({
            id: 1,
            name: "Reader",
            email: "reader@example.com",
            ai_consent: false,
            entitlement: { active: true, ends_at: "2099-01-01T00:00:00Z" },
          }),
        );
      if (path.endsWith("/captures")) {
        const body = JSON.parse(init?.body as string);
        const item = {
          id: 1,
          title: "example.com",
          type: "web_article",
          original_url: body.url,
          extraction_status: "queued",
          reading_status: "unread",
          captured_at: "2026-10-14T12:00:00Z",
          version: 1,
          archived: false,
        };
        documents.push(item);
        return new Response(JSON.stringify(item), { status: 202 });
      }
      if (path.includes("/documents"))
        return new Response(JSON.stringify({ data: documents, last_page: 1 }));
      return new Response("[]");
    });
    vi.stubGlobal("fetch", fetchMock);
    render(<App />);
    await screen.findByRole("heading", { name: "Your reading space" });
    fireEvent.click(screen.getByRole("button", { name: "＋ Save a link" }));
    fireEvent.change(screen.getByLabelText("Article URL"), {
      target: { value: "https://example.com/article" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Save to library" }));
    await waitFor(() =>
      expect(screen.queryByRole("dialog")).not.toBeInTheDocument(),
    );
    expect(await screen.findByText("queued")).toBeInTheDocument();
    expect(documents).toHaveLength(1);
  });
  it("opens the public Premium landing without calling the workspace API", () => {
    const fetchMock = vi.fn();
    vi.stubGlobal("fetch", fetchMock);
    window.history.replaceState(null, "", "/premium");
    render(<App />);
    expect(
      screen.getByRole("heading", { name: "Quolivra Premium" }),
    ).toBeVisible();
    expect(
      screen.getByRole("link", { name: "Create a web account" }),
    ).toHaveAttribute("href", "/?auth=register");
    expect(screen.getByRole("link", { name: "Sign in" })).toHaveAttribute(
      "href",
      "/",
    );
    expect(fetchMock).not.toHaveBeenCalled();
  });
  it("opens registration directly from the Premium signup link", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => new Response("{}", { status: 401 })),
    );
    window.history.replaceState(null, "", "/?auth=register");
    render(<App />);
    expect(
      await screen.findByRole("button", { name: "Create account" }),
    ).toBeVisible();
  });
  it("keeps unpaid accounts out of the workspace without loading sources", async () => {
    const fetchMock = vi.fn(
      async () =>
        new Response(
          JSON.stringify({
            id: 1,
            name: "Reader",
            email: "reader@example.com",
            entitlement: { active: false, ends_at: null },
          }),
        ),
    );
    vi.stubGlobal("fetch", fetchMock);
    render(<App />);
    await screen.findByRole("heading", {
      name: "Cloud workspace requires a subscription",
    });
    expect(fetchMock.mock.calls).toHaveLength(1);
    expect(
      screen.queryByRole("button", { name: "Start cloud subscription" }),
    ).not.toBeInTheDocument();
    expect(screen.getByText(/operator to activate Premium/i)).toBeVisible();
    expect(screen.queryByText("YOUR WORKSPACE")).not.toBeInTheDocument();
  });
  it("preserves Unicode offsets when rendering a highlight", () => {
    const h = {
      id: 1,
      selected_text: "idea",
      color: "yellow",
      locator_json: { passage_id: "p0", start: 2, end: 6, content_hash: "x" },
    } as Highlight;
    const { container } = render(<p>{renderHighlights("😀 idea", [h])}</p>);
    expect(container.querySelector("mark")).toHaveTextContent("idea");
    expect(container.textContent).toBe("😀 idea");
  });
  it("does not display a stale highlight over unrelated text", () => {
    const h = {
      id: 1,
      selected_text: "old",
      color: "yellow",
      locator_json: { passage_id: "p0", start: 0, end: 3, content_hash: "x" },
    } as Highlight;
    const { container } = render(<p>{renderHighlights("new source", [h])}</p>);
    expect(container.querySelector("mark")).toBeNull();
  });

  it("clears private reader and annotation state when accounts change", async () => {
    const source = {
      id: 7,
      title: "Private source A",
      type: "text",
      extraction_status: "ready",
      reading_status: "unread",
      captured_at: "2026-10-14T12:00:00Z",
      version: 1,
      archived: false,
      passages: [{ id: "p0", type: "p", text: "Private source content A" }],
    };
    let account = "A";
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string) => {
        if (url.includes("csrf-cookie"))
          return new Response(null, { status: 204 });
        if (url.endsWith("/auth/logout"))
          return new Response(null, { status: 204 });
        if (url.endsWith("/auth/login")) {
          account = "B";
          return new Response(
            JSON.stringify({
              user: {
                id: 2,
                name: "Reader B",
                email: "b@example.com",
                entitlement: { active: true, ends_at: "2099-01-01T00:00:00Z" },
              },
            }),
          );
        }
        if (url.endsWith("/me"))
          return new Response(
            JSON.stringify({
              id: 1,
              name: "Reader A",
              email: "a@example.com",
              entitlement: { active: true, ends_at: "2099-01-01T00:00:00Z" },
            }),
          );
        if (url.endsWith("/documents/7/progress"))
          return new Response(
            JSON.stringify({ version: 0, progress_value: 0 }),
          );
        if (url.endsWith("/documents/7"))
          return new Response(JSON.stringify(source));
        if (url.includes("/documents"))
          return new Response(
            JSON.stringify({
              data: account === "A" ? [source] : [],
              last_page: 1,
            }),
          );
        if (url.endsWith("/notes"))
          return new Response(
            JSON.stringify(
              account === "A"
                ? [
                    {
                      id: 1,
                      body: "Private note A",
                      version: 1,
                      document_id: 7,
                    },
                  ]
                : [],
            ),
          );
        return new Response("[]");
      }),
    );
    render(<App />);
    await screen.findByRole("button", { name: /^Private source A/ });
    fireEvent.click(screen.getByRole("button", { name: /^Private source A/ }));
    await screen.findByText("Private source content A");
    fireEvent.click(screen.getByRole("button", { name: "Sign out" }));
    await screen.findByRole("heading", { name: "Welcome back" });
    fireEvent.change(screen.getByLabelText("Email"), {
      target: { value: "b@example.com" },
    });
    fireEvent.change(screen.getByLabelText("Password"), {
      target: { value: "password" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Sign in" }));
    await screen.findByRole("heading", { name: "Your reading space" });
    expect(
      screen.queryByText("Private source content A"),
    ).not.toBeInTheDocument();
    expect(screen.queryByText("Private note A")).not.toBeInTheDocument();
    expect(screen.queryByText("Private source A")).not.toBeInTheDocument();
  });
});

describe("device preferences and automatic resume", () => {
  it("restores the global theme before opening a source and retains it across navigation and remount", async () => {
    window.localStorage.setItem("reading.theme", "dark");
    workspaceFixture();
    const first = render(<App />);
    await screen.findByRole("button", { name: "Toggle light/dark theme" });
    expect(document.documentElement.dataset.theme).toBe("dark");
    fireEvent.click(
      (
        await screen.findByText("Research source", { selector: "strong" })
      ).closest("button")!,
    );
    expect(await screen.findByLabelText("Reader theme")).toHaveValue("dark");
    fireEvent.change(screen.getByLabelText("Reader theme"), {
      target: { value: "light" },
    });
    expect(window.localStorage.getItem("reading.theme")).toBe("light");
    fireEvent.click(screen.getByRole("button", { name: "← Library" }));
    expect(document.documentElement.dataset.theme).toBe("light");
    first.unmount();
    render(<App />);
    await screen.findByRole("button", { name: "Toggle light/dark theme" });
    expect(document.documentElement.dataset.theme).toBe("light");
  });
  it("opens a saved reader by ID even when absent from the current library page and restores a device checkpoint", async () => {
    const base = workspaceFixture([], [], {
      passages: [
        { id: "p0", type: "p", text: "First paragraph" },
        { id: "p1", type: "p", text: "Restored paragraph" },
      ],
    });
    vi.stubGlobal(
      "fetch",
      vi.fn((url: string, init?: RequestInit) =>
        String(url).includes("/documents?")
          ? Promise.resolve(
              new Response(JSON.stringify({ data: [], last_page: 1 })),
            )
          : base(url, init),
      ),
    );
    window.localStorage.setItem("reading.active:1", "7");
    window.localStorage.setItem(
      "reading.position:1:7",
      JSON.stringify({ passage_id: "p1", fraction: 0 }),
    );
    const scroll = vi.spyOn(Element.prototype, "scrollIntoView");
    render(<App />);
    await screen.findByText("Restored paragraph");
    await waitFor(() => expect(scroll).toHaveBeenCalled());
    expect(
      scroll.mock.instances.some((el) => (el as Element).id === "p1"),
    ).toBe(true);
    fireEvent.click(screen.getByRole("button", { name: "← Library" }));
    expect(window.localStorage.getItem("reading.active:1")).toBeNull();
    scroll.mockRestore();
  });
  it("restores under StrictMode without replacing a deliberate navigation", async () => {
    workspaceFixture();
    window.localStorage.setItem("reading.active:1", "7");
    render(
      <StrictMode>
        <App />
      </StrictMode>,
    );
    await screen.findByLabelText("Reader theme");
    fireEvent.click(screen.getByRole("button", { name: "← Library" }));
    expect(window.localStorage.getItem("reading.active:1")).toBeNull();
    expect(screen.queryByLabelText("Reader theme")).not.toBeInTheDocument();
  });
  it("flushes a passage fraction on pagehide without writing synchronized progress", async () => {
    const calls = workspaceFixture([], [], {
      passages: [
        { id: "p0", type: "p", text: "Earlier passage" },
        { id: "p1", type: "p", text: "Current passage" },
      ],
    });
    window.localStorage.setItem("reading.active:1", "7");
    render(<App />);
    await screen.findByText("Current passage");
    expect(
      screen.queryByRole("button", {
        name: /Resume here|Bookmark this position/i,
      }),
    ).not.toBeInTheDocument();
    await waitFor(() =>
      expect(calls.mock.calls.some(([url]) => url.endsWith("/progress"))).toBe(
        true,
      ),
    );
    const rect = vi
      .spyOn(Element.prototype, "getBoundingClientRect")
      .mockImplementation(function (this: Element) {
        return this.id === "p1"
          ? new DOMRect(0, -500, 500, 2000)
          : new DOMRect(0, -1200, 500, 200);
      });
    fireEvent.scroll(window);
    fireEvent(window, new Event("pagehide"));
    expect(
      JSON.parse(window.localStorage.getItem("reading.position:1:7")!),
    ).toEqual({ passage_id: "p1", fraction: 0.25 });
    expect(
      calls.mock.calls.some(
        ([url, init]) => url.endsWith("/progress") && init?.method !== "GET",
      ),
    ).toBe(false);
    rect.mockRestore();
  });
  it("publishes the current passage and fraction to the cloud on request", async () => {
    const calls = workspaceFixture([], [], {
      passages: [
        { id: "p0", type: "p", text: "Earlier passage" },
        { id: "p1", type: "p", text: "Current passage" },
      ],
    });
    window.localStorage.setItem("reading.active:1", "7");
    render(<App />);
    await screen.findByText("Current passage");
    const rect = vi
      .spyOn(Element.prototype, "getBoundingClientRect")
      .mockImplementation(function (this: Element) {
        return this.id === "p1"
          ? new DOMRect(0, -500, 500, 2000)
          : new DOMRect(0, -1200, 500, 200);
      });
    try {
      fireEvent.scroll(window);
      fireEvent.click(
        screen.getByRole("button", { name: "Save cloud position" }),
      );
      await waitFor(() => {
        const request = calls.mock.calls.find(
          ([url, init]) => url.endsWith("/progress") && init?.method === "PUT",
        );
        expect(JSON.parse(request?.[1]?.body as string)).toMatchObject({
          position_data_json: { passage_id: "p1", fraction: 0.25 },
        });
      });
    } finally {
      rect.mockRestore();
    }
  });
  it("removes a deleted document session and safely keeps Home", async () => {
    const base = workspaceFixture();
    vi.stubGlobal(
      "fetch",
      vi.fn((url: string, init?: RequestInit) =>
        String(url).endsWith("/documents/7")
          ? Promise.resolve(
              new Response(JSON.stringify({ message: "Deleted" }), {
                status: 404,
              }),
            )
          : base(url, init),
      ),
    );
    window.localStorage.setItem("reading.active:1", "7");
    render(<App />);
    await screen.findByText("Your reading space");
    await waitFor(() =>
      expect(window.localStorage.getItem("reading.active:1")).toBeNull(),
    );
    expect(screen.queryByLabelText("Reader theme")).not.toBeInTheDocument();
  });
  it("does not request a saved source for an unpaid account or another account", async () => {
    const base = workspaceFixture();
    const calls = vi.fn((url: string, init?: RequestInit) =>
      String(url).endsWith("/me")
        ? Promise.resolve(
            new Response(
              JSON.stringify({
                id: 2,
                name: "Unpaid",
                entitlement: { active: false },
              }),
            ),
          )
        : base(url, init),
    );
    vi.stubGlobal("fetch", calls);
    window.localStorage.setItem("reading.active:1", "7");
    window.localStorage.setItem("reading.active:2", "7");
    render(<App />);
    await screen.findByText(/subscription/i, { selector: "h1" });
    expect(
      calls.mock.calls.some(([url]) => String(url).includes("/documents")),
    ).toBe(false);
  });
  it("falls back from corrupt or missing passage checkpoints and reports blocked preference writes", async () => {
    workspaceFixture();
    window.localStorage.setItem("reading.active:1", "7");
    window.localStorage.setItem("reading.position:1:7", "{invalid");
    render(<App />);
    await screen.findByLabelText("Reader theme");
    const storage = vi
      .spyOn(window.localStorage, "setItem")
      .mockImplementation(() => {
        throw new Error("Quota");
      });
    fireEvent.change(screen.getByLabelText("Reader theme"), {
      target: { value: "dark" },
    });
    expect(document.documentElement.dataset.theme).toBe("dark");
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Could not save theme",
    );
    storage.mockRestore();
  });
});
