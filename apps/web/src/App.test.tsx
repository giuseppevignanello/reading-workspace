import { describe, it, expect, vi, afterEach } from "vitest";
import { render, screen, fireEvent, waitFor } from "@testing-library/react";
import App from "./App";
import { renderHighlights } from "./highlights";
import type { Highlight } from "./types";
afterEach(() => vi.unstubAllGlobals());
describe("Reading workspace", () => {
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
            entitlement:{active:true,ends_at:"2099-01-01T00:00:00Z"},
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
    await screen.findByRole("heading", { name: "Welcome back, Reader." });
    fireEvent.click(screen.getByRole("button", { name: "＋ Save a link" }));
    fireEvent.change(screen.getByLabelText("Article URL"), {
      target: { value: "https://example.com/article" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Save to inbox" }));
    await waitFor(() =>
      expect(screen.queryByRole("dialog")).not.toBeInTheDocument(),
    );
    expect(await screen.findByText("queued")).toBeInTheDocument();
    expect(documents).toHaveLength(1);
  });
  it("keeps unpaid accounts out of the workspace without loading sources",async()=>{
    const fetchMock=vi.fn(async()=>new Response(JSON.stringify({id:1,name:"Reader",email:"reader@example.com",entitlement:{active:false,ends_at:null}})));
    vi.stubGlobal("fetch",fetchMock);render(<App/>);
    await screen.findByRole("heading",{name:"Cloud workspace requires a subscription"});
    expect(fetchMock.mock.calls).toHaveLength(1);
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
              user: { id: 2, name: "Reader B", email: "b@example.com",entitlement:{active:true,ends_at:"2099-01-01T00:00:00Z"} },
            }),
          );
        }
        if (url.endsWith("/me"))
          return new Response(
            JSON.stringify({ id: 1, name: "Reader A", email: "a@example.com",entitlement:{active:true,ends_at:"2099-01-01T00:00:00Z"} }),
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
    await screen.findByRole("heading", { name: "Welcome back, Reader." });
    expect(
      screen.queryByText("Private source content A"),
    ).not.toBeInTheDocument();
    expect(screen.queryByText("Private note A")).not.toBeInTheDocument();
    expect(screen.queryByText("Private source A")).not.toBeInTheDocument();
  });
});
