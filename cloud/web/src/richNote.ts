import type { JSONContent } from "@tiptap/core";

function literal(text: string): string {
  return text.replace(
    /&(lt|gt|amp|quot|apos|#39);/g,
    (entity) =>
      ({
        "&lt;": "<",
        "&gt;": ">",
        "&amp;": "&",
        "&quot;": '"',
        "&apos;": "'",
        "&#39;": "'",
      })[entity]!,
  );
}

// Preserve unsupported syntax as literal text. Never parse user HTML or embeds.
export function inlineDocument(
  text: string,
  marks: { type: string }[] = [],
  depth = 0,
): JSONContent[] {
  if (!text) return [];
  if (depth > 8) return [{ type: "text", text, marks }];
  const pattern =
    /\\([\\`*{}[\]()#+.!_<>~-])|\*\*\*(.+?)\*\*\*|\*\*(.+?)\*\*|~~(.+?)~~|`([^`]+)`|\*([^*]+)\*|_([^_]+)_/g;
  const nodes: JSONContent[] = [];
  let offset = 0;
  for (const m of text.matchAll(pattern)) {
    if (m.index! > offset)
      nodes.push({
        type: "text",
        text: literal(text.slice(offset, m.index)),
        marks,
      });
    if (m[1]) nodes.push({ type: "text", text: m[1], marks });
    else if (m[5])
      nodes.push({
        type: "text",
        text: m[5],
        marks: [...marks, { type: "code" }],
      });
    else {
      const styles = m[2]
        ? ["bold", "italic"]
        : m[3]
          ? ["bold"]
          : m[4]
            ? ["strike"]
            : ["italic"];
      nodes.push(
        ...inlineDocument(
          m[2] ?? m[3] ?? m[4] ?? m[6] ?? m[7],
          [...marks, ...styles.map((type) => ({ type }))],
          depth + 1,
        ),
      );
    }
    offset = m.index! + m[0].length;
  }
  if (offset < text.length)
    nodes.push({ type: "text", text: literal(text.slice(offset)), marks });
  return nodes;
}
export function noteDocument(body: string): JSONContent {
  const content: JSONContent[] = [];
  const lines = body.split("\n");
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i],
      heading = /^(#{1,3}) (.*)$/.exec(line),
      list = /^(- |\d+\. )(.*)$/.exec(line);
    if (heading)
      content.push({
        type: "heading",
        attrs: { level: heading[1].length },
        content: inlineDocument(heading[2]),
      });
    else if (list) {
      const ordered = list[1] !== "- ",
        items: JSONContent[] = [];
      const start = ordered ? Number.parseInt(line) : 1;
      while (i < lines.length && (ordered ? /^\d+\. / : /^- /).test(lines[i])) {
        items.push({
          type: "listItem",
          content: [
            {
              type: "paragraph",
              content: inlineDocument(
                lines[i].replace(ordered ? /^\d+\. / : /^- /, ""),
              ),
            },
          ],
        });
        i++;
      }
      i--;
      content.push({
        type: ordered ? "orderedList" : "bulletList",
        attrs: ordered ? { start } : undefined,
        content: items,
      });
    } else if (line.startsWith("> "))
      content.push({
        type: "blockquote",
        content: [
          { type: "paragraph", content: inlineDocument(line.slice(2)) },
        ],
      });
    else content.push({ type: "paragraph", content: inlineDocument(line) });
  }
  return { type: "doc", content };
}

export function noteSummary(body: string, limit = 60): string {
  function lines(node: JSONContent): string[] {
    if (["paragraph", "heading"].includes(node.type ?? ""))
      return [(node.content ?? []).map((n) => n.text ?? "").join("")];
    return (node.content ?? []).flatMap(lines);
  }
  return [...lines(noteDocument(body)).join(" ")].slice(0, limit).join("");
}
