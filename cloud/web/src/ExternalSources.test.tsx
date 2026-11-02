import { afterEach, describe, expect, it, vi } from "vitest";
import {
  fireEvent,
  render,
  screen,
  waitFor,
  within,
} from "@testing-library/react";
import App from "./App";
import { fillRich } from "./test-editor";
import type { Document, Note } from "./types";

function fixture({
  failCreate = false,
  failAppend = false,
  inactive = false,
} = {}) {
  let source: Document | null = null;
  let notes: Note[] = [];
  let nextId = 20;
  let conflict = false;
  const fetchMock = vi.fn(async (url: string, init?: RequestInit) => {
    const path = String(url).replace("/api/v1/", "");
    const method = init?.method ?? "GET";
    const payload = init?.body ? JSON.parse(init.body as string) : {};
    const response = (body: unknown, status = 200) =>
      new Response(JSON.stringify(body), { status });
    if (path === "me")
      return response({
        id: 1,
        name: "Reader",
        entitlement: { active: !inactive, ends_at: "2099-01-01T00:00:00Z" },
      });
    if (path === "auth/csrf") return response({});
    if (path === "documents/external" && method === "POST") {
      if (failCreate) {
        failCreate = false;
        return response({ message: "Write failed" }, 422);
      }
      source = {
        id: 7,
        type: "external",
        title: payload.title,
        author: payload.author,
        metadata_json: {
          citation: payload.citation,
          source_uuid: "source-uuid",
        },
        has_file: false,
        version: 1,
        captured_at: "2026-10-30",
        reading_status: "unread",
        archived: false,
      };
      return response(source, 201);
    }
    if (path.startsWith("documents?"))
      return response({ data: source ? [source] : [], last_page: 1 });
    if (path === "documents/7") return response(source);
    if (path === "notes" && method === "GET") return response(notes);
    if (path === "notes" && method === "POST") {
      const note: Note = {
        id: nextId++,
        body: payload.body,
        title: payload.title,
        document_id: payload.document_id,
        version: 1,
        metadata_json:
          payload.kind === "draft"
            ? { kind: "draft", references: [] }
            : {
                note_key: "note-" + nextId,
                source_reference: {
                  kind: "external",
                  source_uuid: "source-uuid",
                  title: source!.title,
                  author: source!.author,
                  citation: source!.metadata_json?.citation,
                  location: payload.external_location,
                },
              },
      };
      notes = [...notes, note];
      return response(note, 201);
    }
    if (/^notes\/\d+$/.test(path) && method === "PATCH") {
      const current = notes.find(
        (note) => note.id === Number(path.split("/")[1]),
      )!;
      if (conflict || current.version !== payload.version)
        return response(
          { message: "This item changed. Your edit has not been discarded." },
          409,
        );
      const saved = {
        ...current,
        body: payload.body,
        version: current.version + 1,
        metadata_json: {
          ...current.metadata_json,
          source_reference: {
            ...current.metadata_json!.source_reference!,
            location: payload.external_location,
          },
        },
      };
      notes = notes.map((note) => (note.id === saved.id ? saved : note));
      return response(saved);
    }
    if (/^notes\/\d+\/entries$/.test(path)) {
      if (failAppend) {
        failAppend = false;
        return response({ message: "Append failed" }, 422);
      }
      const draft = notes.find(
        (note) => note.id === Number(path.split("/")[1]),
      )!;
      const note = notes.find((note) => note.id === payload.note_id)!;
      const saved = {
        ...draft,
        version: draft.version + 1,
        metadata_json: {
          ...draft.metadata_json,
          references: [
            ...(draft.metadata_json?.references ?? []),
            {
              ...note.metadata_json!.source_reference!,
              note_key: note.metadata_json!.note_key,
              note_body: note.body,
            },
          ],
        },
      };
      notes = notes.map((note) => (note.id === saved.id ? saved : note));
      return response(saved);
    }
    return response([]);
  });
  vi.stubGlobal("fetch", fetchMock);
  return {
    fetchMock,
    notes: () => notes,
    conflict: (value: boolean) => {
      conflict = value;
    },
  };
}

afterEach(() => vi.unstubAllGlobals());
async function createSource() {
  fireEvent.click(
    await screen.findByRole("button", { name: "＋ Source without a file" }),
  );
  const dialog = screen.getByRole("dialog", {
    name: "Add a source without a file",
  });
  fireEvent.change(within(dialog).getByLabelText("Source title"), {
    target: { value: "Paper book 😀" },
  });
  fireEvent.change(within(dialog).getByLabelText("Author (optional)"), {
    target: { value: "Writer" },
  });
  fireEvent.change(
    within(dialog).getByLabelText(
      "Edition or bibliographic details (optional)",
    ),
    { target: { value: "Edition 2026" } },
  );
  fireEvent.click(
    within(dialog).getByRole("button", { name: "Create notebook" }),
  );
}

describe("Sources without files", () => {
  it("creates an external notebook, saves manual references, and reuses the saved note and created destination after append failure", async () => {
    const data = fixture({ failAppend: true });
    render(<App />);
    await createSource();
    expect(
      await screen.findByRole("heading", { name: "Paper book 😀" }),
    ).toBeInTheDocument();
    expect(screen.getByText("Writer")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Save note" })).toBeDisabled();
    fireEvent.change(screen.getByLabelText("Page or chapter (optional)"), {
      target: { value: "pp. 24–26" },
    });
    fillRich(
      screen.getByRole("textbox", { name: "Note text" }),
      "A useful connection",
    );
    fireEvent.click(screen.getByRole("button", { name: "Save note" }));
    await screen.findByRole("button", { name: "Update note" });
    expect(data.notes().filter((note) => note.document_id === 7)).toHaveLength(
      1,
    );
    fireEvent.click(screen.getByText("Add to a writing document"));
    fireEvent.change(
      screen.getByRole("combobox", { name: "Destination draft" }),
      { target: { value: "new" } },
    );
    fireEvent.change(
      screen.getByRole("textbox", { name: "New document title" }),
      { target: { value: "My essay" } },
    );
    fireEvent.click(
      screen.getByRole("button", { name: "Create document and add note" }),
    );
    await screen.findByText("Append failed");
    expect(
      data.notes().filter((note) => note.metadata_json?.kind === "draft"),
    ).toHaveLength(1);
    fireEvent.click(screen.getByRole("button", { name: "Add to draft" }));
    await screen.findByText("Added to document");
    expect(data.notes().filter((note) => note.document_id === 7)).toHaveLength(
      1,
    );
    const draft = data
      .notes()
      .find((note) => note.metadata_json?.kind === "draft")!;
    expect(draft.metadata_json?.references?.[0]).toMatchObject({
      kind: "external",
      location: "pp. 24–26",
      author: "Writer",
      citation: "Edition 2026",
      note_body: "A useful connection",
    });
    const notePost = data.fetchMock.mock.calls.find(
      ([url, init]) =>
        url.endsWith("/notes") &&
        init?.method === "POST" &&
        JSON.parse(init.body as string).document_id,
    )!;
    const payload = JSON.parse(notePost[1]!.body as string);
    expect(payload).toMatchObject({
      document_id: 7,
      external_location: "pp. 24–26",
    });
    expect(payload.locator_json).toBeUndefined();
    expect(payload.selected_text).toBeUndefined();
    fireEvent.click(screen.getByRole("button", { name: "← Back to library" }));
    fireEvent.click(
      within(
        screen.getByRole("navigation", { name: "Main navigation" }),
      ).getByRole("button", { name: /Documents/ }),
    );
    await screen.findByRole("heading", { name: "Paper book 😀 — notes" });
    fireEvent.click(
      screen.getAllByRole("button", { name: "See reference" })[0],
    );
    expect(
      await screen.findByText("Writer · Edition 2026 · pp. 24–26"),
    ).toBeInTheDocument();
  });

  it("retains source input on failure, protects unsaved notes on navigation, and retains conflicting edits", async () => {
    const data = fixture({ failCreate: true });
    render(<App />);
    await createSource();
    expect(await screen.findByRole("alert")).toHaveTextContent("Write failed");
    expect(screen.getByLabelText("Source title")).toHaveValue("Paper book 😀");
    fireEvent.click(screen.getByRole("button", { name: "Create notebook" }));
    await screen.findByRole("heading", { name: "Paper book 😀" });
    fillRich(
      screen.getByRole("textbox", { name: "Note text" }),
      "Unfinished idea",
    );
    const confirm = vi.spyOn(window, "confirm").mockReturnValue(false);
    fireEvent.click(screen.getByRole("button", { name: "← Back to library" }));
    expect(confirm).toHaveBeenCalledWith("Discard unsaved note changes?");
    expect(
      screen.getByRole("textbox", { name: "Note text" }),
    ).toHaveTextContent("Unfinished idea");
    fireEvent.click(screen.getByRole("button", { name: "Save note" }));
    await screen.findByRole("button", { name: "Update note" });
    data.conflict(true);
    fillRich(
      screen.getByRole("textbox", { name: "Note text" }),
      "Conflicting idea",
    );
    fireEvent.click(screen.getByRole("button", { name: "Update note" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "This item changed",
    );
    expect(
      screen.getByRole("textbox", { name: "Note text" }),
    ).toHaveTextContent("Conflicting idea");
    expect(data.notes()[0].body).toBe("Unfinished idea");
    expect(data.notes()).toHaveLength(1);
    confirm.mockRestore();
  });

  it("does not expose the new capture or content routes without an active subscription", async () => {
    const data = fixture({ inactive: true });
    render(<App />);
    await waitFor(() =>
      expect(
        screen.queryByText("Opening your workspace…"),
      ).not.toBeInTheDocument(),
    );
    expect(
      screen.queryByRole("button", { name: "＋ Source without a file" }),
    ).not.toBeInTheDocument();
    expect(
      data.fetchMock.mock.calls.some(
        ([url]) => url.includes("/documents") || url.endsWith("/notes"),
      ),
    ).toBe(false);
  });
});
