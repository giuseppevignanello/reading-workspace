import { act } from "@testing-library/react";
import type { Editor } from "@tiptap/core";
import { noteDocument } from "./richNote";
export function richEditor(element: HTMLElement) {
  return (element as HTMLElement & { editor: Editor }).editor;
}
export function fillRich(element: HTMLElement, body: string) {
  act(() => {
    richEditor(element).commands.setContent(noteDocument(body));
  });
}
export function selectRich(element: HTMLElement, from: number, to: number) {
  act(() => {
    richEditor(element).commands.setTextSelection({
      from: from + 1,
      to: to + 1,
    });
  });
}
