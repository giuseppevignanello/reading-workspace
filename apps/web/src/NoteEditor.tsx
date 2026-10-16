import { useEffect, useRef, type CSSProperties, type ReactNode } from "react";
import { EditorContent, useEditor } from "@tiptap/react";
import StarterKit from "@tiptap/starter-kit";
import { Markdown } from "@tiptap/markdown";
import { inlineDocument, noteDocument } from "./richNote";

import { type NoteStyle } from "./noteFormatting";

const tools: [NoteStyle, string, string][] = [
  ["bold", "Bold", "B"],
  ["italic", "Italic", "I"],
  ["strike", "Strikethrough", "S̶"],
  ["code", "Inline code", "<>"],
  ["heading", "Heading", "H"],
  ["bullet", "Bullet list", "•"],
  ["numbered", "Numbered list", "1."],
  ["quote", "Quote", "❝"],
];

// Only text and these explicit elements are rendered; HTML and links remain text.
function noteInline(text: string): ReactNode {
  return inlineDocument(text).map((node, i) => {
    let child: ReactNode = node.text;
    for (const mark of [...(node.marks ?? [])].reverse()) {
      const Tag = (
        { bold: "strong", italic: "em", strike: "del", code: "code" } as const
      )[mark.type as "bold"];
      child = <Tag key={`${i}-${mark.type}`}>{child}</Tag>;
    }
    return <span key={i}>{child}</span>;
  });
}

export function NoteBody({ body }: { body: string }) {
  const lines = body.split("\n");
  const blocks: ReactNode[] = [];
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const heading = /^(#{1,3}) (.*)$/.exec(line);
    const list = /^(- |\d+\. )/.exec(line);
    if (heading) {
      const Tag = `h${heading[1].length + 2}` as "h3" | "h4" | "h5";
      blocks.push(<Tag key={i}>{noteInline(heading[2])}</Tag>);
    } else if (list) {
      const ordered = list[1] !== "- ";
      const items: ReactNode[] = [];
      const start = ordered ? Number.parseInt(line, 10) : undefined;
      while (i < lines.length && (ordered ? /^\d+\. / : /^- /).test(lines[i])) {
        items.push(
          <li key={i}>
            {noteInline(lines[i].replace(ordered ? /^\d+\. / : /^- /, ""))}
          </li>,
        );
        i++;
      }
      i--;
      blocks.push(
        ordered ? (
          <ol key={i} start={start}>
            {items}
          </ol>
        ) : (
          <ul key={i}>{items}</ul>
        ),
      );
    } else if (line.startsWith("> "))
      blocks.push(<blockquote key={i}>{noteInline(line.slice(2))}</blockquote>);
    else blocks.push(<p key={i}>{line ? noteInline(line) : <br />}</p>);
  }
  return <div className="note-body">{blocks}</div>;
}

export function NoteEditor({
  value,
  onChange,
  label,
  disabled = false,
  autoFocus = false,
  rows = 8,
}: {
  value: string;
  onChange: (value: string) => void;
  label: string;
  disabled?: boolean;
  required?: boolean;
  autoFocus?: boolean;
  rows?: number;
  placeholder?: string;
}) {
  const last = useRef(value);
  const editor = useEditor({
    extensions: [
      StarterKit.configure({
        link: false,
        underline: false,
        codeBlock: false,
        horizontalRule: false,
        heading: { levels: [1, 2, 3] },
      }),
      Markdown,
    ],
    content: noteDocument(value),
    editable: !disabled,
    autofocus: autoFocus ? "end" : false,
    shouldRerenderOnTransaction: true,
    editorProps: {
      attributes: {
        role: "textbox",
        "aria-label": label,
        "aria-multiline": "true",
        class: "visual-note-input",
      },
    },
    onUpdate: ({ editor }) => {
      const body = editor.isEmpty ? "" : editor.getMarkdown();
      last.current = body;
      onChange(body);
    },
  });
  useEffect(() => {
    if (editor && value !== last.current) {
      editor.commands.setContent(noteDocument(value), { emitUpdate: false });
      last.current = value;
    }
  }, [editor, value]);
  useEffect(() => {
    editor?.setEditable(!disabled, false);
  }, [editor, disabled]);
  function apply(style: NoteStyle) {
    if (!editor || disabled) return;
    const chain = editor.chain().focus();
    switch (style) {
      case "bold":
        chain.toggleBold().run();
        break;
      case "italic":
        chain.toggleItalic().run();
        break;
      case "strike":
        chain.toggleStrike().run();
        break;
      case "code":
        chain.toggleCode().run();
        break;
      case "heading":
        chain.toggleHeading({ level: 2 }).run();
        break;
      case "bullet":
        chain.toggleBulletList().run();
        break;
      case "numbered":
        chain.toggleOrderedList().run();
        break;
      case "quote":
        chain.toggleBlockquote().run();
        break;
    }
  }
  const active = (style: NoteStyle) =>
    editor?.isActive(
      (
        {
          bullet: "bulletList",
          numbered: "orderedList",
          quote: "blockquote",
        } as Partial<Record<NoteStyle, string>>
      )[style] ?? style,
    ) ?? false;
  return (
    <div
      className="formatted-note-editor"
      style={
        {
          "--editor-min-height": `${Math.min(rows, 16) * 1.5}em`,
        } as CSSProperties
      }
    >
      <div
        className="note-format-toolbar"
        role="toolbar"
        aria-label={`${label} formatting`}
      >
        {tools.map(([style, name, glyph]) => (
          <button
            type="button"
            key={style}
            aria-label={name}
            title={name}
            aria-pressed={active(style)}
            disabled={disabled || !editor}
            onMouseDown={(e) => e.preventDefault()}
            onClick={() => apply(style)}
          >
            {glyph}
          </button>
        ))}
        <button
          type="button"
          aria-label="Undo"
          disabled={disabled || !editor?.can().undo()}
          onClick={() => editor?.chain().focus().undo().run()}
        >
          ↶
        </button>
        <button
          type="button"
          aria-label="Redo"
          disabled={disabled || !editor?.can().redo()}
          onClick={() => editor?.chain().focus().redo().run()}
        >
          ↷
        </button>
      </div>
      <EditorContent editor={editor} />
    </div>
  );
}
