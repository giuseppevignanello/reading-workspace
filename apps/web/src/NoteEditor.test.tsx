import { selectRich } from "./test-editor";
import { noteDocument } from "./richNote";
import type { JSONContent } from "@tiptap/core";
import { useState } from "react";
import { describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import cases from "../../../fixtures/note-formatting.json";
import { NoteBody, NoteEditor } from "./NoteEditor";

describe("portable note formatting", () => {
  for (const example of cases)
    it(example.name, () => {
      const doc = noteDocument(example.body);
      function lines(node: JSONContent): string[] {
        if (["paragraph", "heading"].includes(node.type!))
          return [(node.content ?? []).map((n) => n.text ?? "").join("")];
        return (node.content ?? []).flatMap(lines);
      }
      expect(lines(doc).join("\n")).toBe(example.plain);
      const expected = "mark" in example ? example.mark : undefined;
      if (expected)
        expect(JSON.stringify(doc)).toContain(`"type":"${expected}"`);
    });
  it("renders nested styles, lists, quotes and literal untrusted HTML without active links", () => {
    const { container } = render(
      <NoteBody
        body={
          "## Title\n**bold and *italic* inside**\n~~old~~ `code`\n- one\n- two\n3. third\n> quotation\n<img src=x onerror=alert(1)>\n[bad](javascript:alert(1))"
        }
      />,
    );
    expect(screen.getByRole("heading", { name: "Title" })).toBeInTheDocument();
    expect(container.querySelector("strong em")).toHaveTextContent("italic");
    expect(container.querySelector("del")).toHaveTextContent("old");
    expect(container.querySelector("code")).toHaveTextContent("code");
    expect(container.querySelectorAll("ul li")).toHaveLength(2);
    expect(container.querySelector("ol")).toHaveAttribute("start", "3");
    expect(container.querySelector("blockquote")).toHaveTextContent(
      "quotation",
    );
    expect(container.querySelector("img, a, script")).toBeNull();
    expect(
      screen.getByText("<img src=x onerror=alert(1)>"),
    ).toBeInTheDocument();
  });
  it("edits styled text directly, toggles marks and preserves the saved body", async () => {
    function Editor() {
      const [value, setValue] = useState("😀 café");
      return (
        <>
          <NoteEditor value={value} onChange={setValue} label="Source note" />
          <output aria-label="Saved body">{value}</output>
        </>
      );
    }
    render(<Editor />);
    const input = screen.getByLabelText("Source note");
    selectRich(input, 3, 7);
    fireEvent.click(screen.getByRole("button", { name: "Bold" }));
    await waitFor(() =>
      expect(input.querySelector("strong")).toHaveTextContent("café"),
    );
    expect(input).toHaveTextContent("😀 café");
    expect(input.textContent).not.toContain("**");
    expect(screen.getByLabelText("Saved body")).toHaveTextContent(
      "😀 **café**",
    );
    fireEvent.click(screen.getByRole("button", { name: "Italic" }));
    expect(input.querySelector("em")).toHaveTextContent("café");
    fireEvent.click(screen.getByRole("button", { name: "Bold" }));
    expect(input.querySelector("strong")).toBeNull();
    expect(input.querySelector("em")).toHaveTextContent("café");
  });
  it("loads existing styled notes without rewriting the original body or interpreting HTML", () => {
    const onChange = vi.fn();
    const { container } = render(
      <NoteEditor
        value={"**bold**\n<img src=x onerror=alert(1)>"}
        onChange={onChange}
        label="Source note"
      />,
    );
    expect(
      screen.getByLabelText("Source note").querySelector("strong"),
    ).toHaveTextContent("bold");
    expect(container.querySelector("img,script")).toBeNull();
    expect(onChange).not.toHaveBeenCalled();
  });
});
