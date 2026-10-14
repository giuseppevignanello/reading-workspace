import { useCallback, useEffect, useRef, useState } from "react";
import { api, ApiError } from "./api";
import type {
  Answer,
  Document,
  Group,
  Highlight,
  Note,
  Progress,
  User,
} from "./types";
import "./App.css";
import {MultiSourceAi} from "./MultiSourceAi";
import {SubscriptionGate} from "./SubscriptionGate";
import { renderHighlights } from "./highlights";
const navigation = [
  "Home",
  "Inbox",
  "All items",
  "Highlights",
  "Notes",
  "Collections",
  "Tags",
  "Search",
  "AI assistant",
  "Settings",
];
export default function App() {
  const [user, setUser] = useState<User | null>(null),
    [loading, setLoading] = useState(true),
    [error, setError] = useState(""),
    [view, setView] = useState("Home");
  const [items, setItems] = useState<Document[]>([]),
    [notes, setNotes] = useState<Note[]>([]),
    [highlights, setHighlights] = useState<Highlight[]>([]),
    [collections, setCollections] = useState<Group[]>([]),
    [tags, setTags] = useState<Group[]>([]);
  const [selectedSnapshot, setSelected] = useState<Document | null>(null),
    [query, setQuery] = useState(""),
    [filter, setFilter] = useState(""),
    [captureOpen, setCaptureOpen] = useState(false),
    [busy, setBusy] = useState(false),
    [menu, setMenu] = useState(false),
    [collectionFilter, setCollectionFilter] = useState<number | null>(null),
    [searchNotes, setSearchNotes] = useState<Note[]>([]),
    [searchHighlights, setSearchHighlights] = useState<Highlight[]>([]),
    [tagFilter, setTagFilter] = useState<number | null>(null);
  const [page, setPage] = useState(1),
    [lastPage, setLastPage] = useState(1),
    [activeSearch, setActiveSearch] = useState(""),
    [sort, setSort] = useState("captured_at");
  const [displayDate] = useState(() =>
    new Date().toLocaleDateString(undefined, { month: "long", day: "numeric" }),
  );
  const refreshSequence = useRef(0);
  const sessionEpoch = useRef(0);
  function changeUser(next: User | null) {
    sessionEpoch.current++;
    refreshSequence.current++;
    setSelected(null);
    setItems([]);
    setNotes([]);
    setHighlights([]);
    setCollections([]);
    setTags([]);
    setQuery("");
    setActiveSearch("");
    setCollectionFilter(null);
    setTagFilter(null);
    setFilter("");
    setPage(1);
    setView("Home");
    setUser(next);
  }
  const refresh = useCallback(async () => {
    if(!user?.entitlement?.active || !user.entitlement.ends_at || Date.parse(user.entitlement.ends_at)<=Date.now())return;
    const sequence = ++refreshSequence.current;
    const params = new URLSearchParams({ page: String(page), sort });
    if (view === "Inbox") params.set("inbox", "1");
    if (filter) params.set("reading_status", filter);
    if (collectionFilter) params.set("collection_id", String(collectionFilter));
    if (tagFilter) params.set("tag_id", String(tagFilter));
    const [docs, n, h, c, t] = await Promise.all([
      api<{ data: Document[]; last_page: number }>("documents?" + params),
      api<Note[]>("notes"),
      api<Highlight[]>("highlights"),
      api<Group[]>("collections"),
      api<Group[]>("tags"),
    ]);
    if (sequence !== refreshSequence.current) return;
    if (activeSearch && ["Search", "Inbox", "All items"].includes(view)) {
      const result = await api<{
        documents: Document[];
        notes: Note[];
        highlights: Highlight[];
      }>("search?q=" + encodeURIComponent(activeSearch));
      if (sequence !== refreshSequence.current) return;
      setItems(result.documents);
      setSearchNotes(result.notes);
      setSearchHighlights(result.highlights);
      setLastPage(1);
    } else {
      setItems(docs.data);
      setLastPage(docs.last_page);
    }
    setNotes(n);
    setHighlights(h);
    setCollections(c);
    setTags(t);
  }, [page, sort, view, filter, collectionFilter, tagFilter, activeSearch, user]);
  useEffect(() => {
    api<User>("me")
      .then(setUser)
      .catch(() => {})
      .finally(() => setLoading(false));
  }, []);
  useEffect(() => {
    Promise.resolve()
      .then(() => {
        if (user?.entitlement?.active) return refresh();
      })
      .catch((e) => {setError(e.message);if(e instanceof ApiError&&e.status===402&&user)changeUser({...user,entitlement:{...user.entitlement,active:false}});});
  }, [user, refresh]);
  useEffect(() => {
    if (!user?.entitlement?.active) return;
    const timer = setInterval(() => refresh().catch((e) => {if(e instanceof ApiError&&e.status===402)changeUser({...user,entitlement:{...user.entitlement,active:false}});}), 5000);
    return () => clearInterval(timer);
  }, [user, refresh]);
  useEffect(()=>{
    if(!user?.entitlement.active || !user.entitlement.ends_at)return;
    const delay=Math.max(0,Date.parse(user.entitlement.ends_at)-Date.now());
    if(delay>2147483647)return;
    const timer=setTimeout(()=>changeUser({...user,entitlement:{...user.entitlement,active:false}}),delay);
    return ()=>clearTimeout(timer);
  },[user]);
  const latestMetadata = selectedSnapshot
    ? items.find((d) => d.id === selectedSnapshot.id)
    : undefined;
  const selected = selectedSnapshot
    ? {
        ...selectedSnapshot,
        ...latestMetadata,
        passages: selectedSnapshot.passages,
      }
    : null;
  useEffect(() => {
    if (
      selectedSnapshot &&
      latestMetadata &&
      selectedSnapshot.version !== latestMetadata.version
    ) {
      api<Document>(`documents/${selectedSnapshot.id}`)
        .then((d) =>
          setSelected((current) => (current?.id === d.id ? d : current)),
        )
        .catch((e) => setError(e.message));
    }
  }, [selectedSnapshot, latestMetadata]);
  async function openDocument(d: Document) {
    const epoch = sessionEpoch.current;
    try {
      const source = await api<Document>(`documents/${d.id}`);
      if (epoch === sessionEpoch.current) setSelected(source);
    } catch (e) {
      setError((e as Error).message);
    }
  }
  async function run(action: () => Promise<void>) {
    setError("");
    setBusy(true);
    try {
      await action();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Something went wrong.");
    } finally {
      setBusy(false);
    }
  }
  async function search(event: React.FormEvent) {
    event.preventDefault();
    setPage(1);
    setActiveSearch(query.trim());
  }
  if (loading) return <div className="loading">Opening your workspace…</div>;
  if (!user) return <Auth onSuccess={changeUser} />;
  if (!user.entitlement?.active || !user.entitlement.ends_at) return <SubscriptionGate user={user} onChange={changeUser} />;
  const displayItems = items.filter(
    (d) =>
      (view !== "Inbox" || !d.archived) &&
      (!filter || d.reading_status === filter) &&
      (!collectionFilter ||
        d.collections?.some((c) => c.id === collectionFilter)) &&
      (!tagFilter || d.tags?.some((t) => t.id === tagFilter)),
  );
  return (
    <div className="workspace">
      <aside className={"sidebar " + (menu ? "mobile-open" : "")}>
        <a
          className="brand"
          href="#"
          onClick={() => {
            setSelected(null);
            setView("Home");
          }}
        >
          <span className="brand-mark">R</span>Reading Workspace
        </a>
        <p className="eyebrow">YOUR WORKSPACE</p>
        <nav>
          {navigation.map((n, i) => (
            <button
              className={view === n && !selected ? "active" : ""}
              key={n}
              onClick={() => {
                setView(n);
                setPage(1);
                setActiveSearch("");
                setFilter("");
                setSelected(null);
                setCollectionFilter(null);
                setTagFilter(null);
                setMenu(false);
                refresh().catch((e) => setError(e.message));
              }}
            >
              <span className="nav-symbol">
                {["⌂", "▤", "▦", "▰", "✎", "▱", "#", "⌕", "✧", "⚙"][i]}
              </span>
              {n}
              {n === "Inbox" && (
                <span className="count">
                  {
                    items.filter(
                      (d) => !d.archived && d.reading_status === "unread",
                    ).length
                  }
                </span>
              )}
            </button>
          ))}
        </nav>
        <p className="eyebrow collection-heading">COLLECTIONS</p>
        {collections.map((c) => (
          <button
            className={
              "collection-link " + (collectionFilter === c.id ? "active" : "")
            }
            key={c.id}
            onClick={() => {
              setSelected(null);
              setView("All items");
              setCollectionFilter(c.id);
              setPage(1);
              setActiveSearch("");
            }}
          >
            ◦ {c.name}
          </button>
        ))}
        <div className="sidebar-bottom">
          <div className="avatar">{user.name.slice(0, 1)}</div>
          <div>
            <strong>{user.name}</strong>
            <small>Personal workspace</small>
          </div>
          <button
            aria-label="Sign out"
            onClick={() =>
              run(async () => {
                await api("auth/logout", "POST");
                changeUser(null);
                setItems([]);
              })
            }
          >
            ↪
          </button>
        </div>
      </aside>
      <main>
        <header className="topbar">
          <button
            className="menu-button"
            aria-label="Open navigation"
            onClick={() => setMenu(!menu)}
          >
            ☰
          </button>
          <span>{selected ? "Library / " + selected.title : view}</span>
          <div>
            <label className="upload-button">
              ↑ Import
              <input
                type="file"
                accept=".pdf,.epub,.txt"
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (file)
                    run(async () => {
                      const form = new FormData();
                      form.append("file", file);
                      await api("documents", "POST", form);
                      await refresh();
                    });
                  e.target.value = "";
                }}
              />
            </label>
            <button className="primary" onClick={() => setCaptureOpen(true)}>
              ＋ Save a link
            </button>
          </div>
        </header>
        {error && (
          <div className="error" role="alert">
            {error}
            <button onClick={() => setError("")}>Dismiss</button>
          </div>
        )}
        {selected ? (
          <Reader
            document={selected}
            notes={notes.filter((n) => n.document_id === selected.id)}
            highlights={highlights.filter((h) => h.document_id === selected.id)}
            collections={collections}
            onBack={() => setSelected(null)}
            onRefresh={refresh}
            onError={setError}
            onUpdate={setSelected}
          />
        ) : (
          <div className="page">
            <div className="page-heading">
              <div>
                <p className="eyebrow">A LITTLE SPACE TO THINK</p>
                <h1>
                  {view === "Home"
                    ? `Welcome back, ${user.name.split(" ")[0]}.`
                    : view}
                </h1>
                <p className="subtle">
                  {view === "Home"
                    ? "Pick up where you left off, or discover your next good read."
                    : "Your sources, ideas, and connections in one place."}
                </p>
              </div>
              <span className="date">{displayDate}</span>
            </div>
            {view === "Home" && (
              <>
                <div className="stats">
                  <Stat
                    value={
                      items.filter((d) => d.reading_status === "unread").length
                    }
                    label="Waiting to be read"
                  />
                  <Stat
                    value={
                      items.filter((d) => d.reading_status === "reading").length
                    }
                    label="In progress"
                  />
                  <Stat value={highlights.length} label="Ideas highlighted" />
                  <Stat
                    value={
                      items.filter((d) =>
                        ["queued", "processing"].includes(d.extraction_status),
                      ).length
                    }
                    label="Being prepared"
                  />
                </div>
                <h2>
                  Continue reading{" "}
                  <span className="subtle">
                    Make room for a new perspective.
                  </span>
                </h2>
                <div className="cards">
                  {items
                    .filter((d) => d.reading_status === "reading")
                    .slice(0, 3)
                    .map((d) => (
                      <Card
                        key={d.id}
                        document={d}
                        open={() => openDocument(d)}
                      />
                    ))}
                  {!items.some((d) => d.reading_status === "reading") && (
                    <div className="empty-inline">
                      Open a saved source to start reading.
                    </div>
                  )}
                </div>
                <h2>
                  Recently saved{" "}
                  <button
                    className="text-button"
                    onClick={() => setView("Inbox")}
                  >
                    View inbox →
                  </button>
                </h2>
              </>
            )}
            {["Home", "Inbox", "All items", "Search", "AI assistant"].includes(
              view,
            ) && (
              <>
                {view !== "Home" && (
                  <form className="filters" onSubmit={search}>
                    <input
                      aria-label="Search saved sources"
                      placeholder="Search your sources and notes…"
                      value={query}
                      onChange={(e) => setQuery(e.target.value)}
                    />
                    <button>Search</button>
                    <select
                      aria-label="Sort sources"
                      value={sort}
                      onChange={(e) => {
                        setSort(e.target.value);
                        setPage(1);
                      }}
                    >
                      <option value="captured_at">Recently saved</option>
                      <option value="published_at">Publication date</option>
                      <option value="title">Title</option>
                    </select>
                    <select
                      aria-label="Reading status"
                      value={filter}
                      onChange={(e) => {
                        setFilter(e.target.value);
                        setPage(1);
                      }}
                    >
                      <option value="">All reading states</option>
                      {["unread", "reading", "completed"].map((s) => (
                        <option key={s}>{s}</option>
                      ))}
                    </select>
                  </form>
                )}
                {view === "AI assistant" && <MultiSourceAi documents={items} onOpen={openDocument}/>}
                <div className="item-list">
                  {displayItems.slice(0, view === "Home" ? 8 : 50).map((d) => (
                    <div className="item-row" key={d.id}>
                      <button
                        className={"document-icon " + d.type}
                        onClick={() => openDocument(d)}
                      >
                        {d.type === "pdf"
                          ? "PDF"
                          : d.type === "text"
                            ? "TXT"
                            : "↗"}
                      </button>
                      <button
                        className="item-title"
                        onClick={() => openDocument(d)}
                      >
                        <strong>{d.title}</strong>
                        <small>
                          {d.publisher || d.type.replace("_", " ")} ·{" "}
                          {new Date(d.captured_at).toLocaleDateString()}{" "}
                          {d.tags?.map((t) => " · #" + t.name)}
                        </small>
                      </button>
                      <Status document={d} />
                      <button
                        className="row-action"
                        aria-label={"Archive " + d.title}
                        onClick={() =>
                          run(async () => {
                            await api(`documents/${d.id}/archive`, "POST");
                            await refresh();
                          })
                        }
                      >
                        ↓
                      </button>
                    </div>
                  ))}
                </div>
                {!displayItems.length && (
                  <Empty action={() => setCaptureOpen(true)} />
                )}{" "}
                {lastPage > 1 && (
                  <div className="pagination">
                    <button
                      disabled={page === 1}
                      onClick={() => setPage(page - 1)}
                    >
                      Previous
                    </button>
                    <span>
                      Page {page} of {lastPage}
                    </span>
                    <button
                      disabled={page === lastPage}
                      onClick={() => setPage(page + 1)}
                    >
                      Next
                    </button>
                  </div>
                )}
                {view === "Search" && (
                  <>
                    <h2>Matching notes</h2>
                    {searchNotes.map((n) => (
                      <p key={n.id}>{n.body}</p>
                    ))}
                    <h2>Matching highlights</h2>
                    {searchHighlights.map((h) => (
                      <blockquote key={h.id}>{h.selected_text}</blockquote>
                    ))}
                  </>
                )}
              </>
            )}
            {view === "Notes" && (
              <Notes
                notes={notes}
                save={(n, body, title) =>
                  run(async () => {
                    await api(
                      n ? `notes/${n.id}` : "notes",
                      n ? "PATCH" : "POST",
                      { body, title, ...(n ? { version: n.version } : {}) },
                    );
                    await refresh();
                  })
                }
                remove={(n) =>
                  run(async () => {
                    await api(`notes/${n.id}`, "DELETE");
                    await refresh();
                  })
                }
              />
            )}
            {view === "Highlights" && (
              <div>
                {highlights.map((h) => (
                  <div className="note-card" key={h.id}>
                    <blockquote>{h.selected_text}</blockquote>
                    <p>{h.note_text}</p>
                    <button
                      onClick={() => {
                        const d = items.find((d) => d.id === h.document_id);
                        if (d) void openDocument(d);
                      }}
                    >
                      Open source →
                    </button>
                    <button
                      onClick={() =>
                        run(async () => {
                          await api(`highlights/${h.id}`, "DELETE");
                          await refresh();
                        })
                      }
                    >
                      Delete
                    </button>
                  </div>
                ))}
                {!highlights.length && (
                  <p className="subtle">
                    Select a passage in the reader to save your first highlight.
                  </p>
                )}
              </div>
            )}
            {view === "Collections" && (
              <Groups
                groups={collections}
                kind="collections"
                onRefresh={refresh}
                onError={setError}
                open={(id) => {
                  setView("All items");
                  setCollectionFilter(id);
                }}
              />
            )}
            {view === "Tags" && (
              <Groups
                groups={tags}
                kind="tags"
                onRefresh={refresh}
                onError={setError}
                open={(id) => {
                  setView("All items");
                  setTagFilter(id);
                }}
              />
            )}
            {view === "Settings" && (
              <Settings
                user={user}
                onUpdate={(u) =>
                  setUser((current) => (current?.id === u.id ? u : current))
                }
                onDelete={() => changeUser(null)}
                onError={setError}
              />
            )}
            {view === "Home" && (
              <div className="dashboard-bottom">
                <section>
                  <h2>Recent notes</h2>
                  {notes.slice(0, 3).map((n) => (
                    <p key={n.id}>
                      <strong>{n.title || "Untitled note"}</strong>
                      <br />
                      {n.body.slice(0, 140)}
                    </p>
                  ))}
                  {!notes.length && (
                    <p className="subtle">Your next idea starts with a note.</p>
                  )}
                </section>
                <section className="quiet-callout">
                  <span>✧</span>
                  <h2>Read. Reflect. Connect.</h2>
                  <p>Keep the source close and give your ideas room to grow.</p>
                </section>
              </div>
            )}
          </div>
        )}
      </main>
      {captureOpen && (
        <Capture
          collections={collections}
          busy={busy}
          onClose={() => setCaptureOpen(false)}
          onSave={(data) =>
            run(async () => {
              await api("captures", "POST", data);
              await refresh();
              setView("Inbox");
              setSelected(null);
              setCaptureOpen(false);
            })
          }
        />
      )}
    </div>
  );
}
function Stat({ value, label }: { value: number; label: string }) {
  return (
    <div>
      <strong>{value}</strong>
      <span>{label}</span>
    </div>
  );
}
function Status({ document: d }: { document: Document }) {
  return (
    <span className={"status " + d.extraction_status}>
      {["ready", "partial"].includes(d.extraction_status)
        ? d.reading_status
        : d.extraction_status}
    </span>
  );
}
function Card({ document: d, open }: { document: Document; open: () => void }) {
  return (
    <button className="reading-card" onClick={open}>
      <span className="eyebrow">{d.publisher || d.type}</span>
      <h3>{d.title}</h3>
      <Status document={d} />
      <span className="card-arrow">↗</span>
    </button>
  );
}
function Empty({ action }: { action: () => void }) {
  return (
    <div className="empty">
      <span>▤</span>
      <h2>Your next good read belongs here.</h2>
      <p>Save an article or import a PDF to start your workspace.</p>
      <button className="primary" onClick={action}>
        Save your first link
      </button>
    </div>
  );
}
function Auth({ onSuccess }: { onSuccess: (u: User) => void }) {
  const [register, setRegister] = useState(false),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  return (
    <div className="auth">
      <div className="auth-story">
        <span className="brand-mark">R</span>
        <p className="eyebrow">READING WORKSPACE</p>
        <h1>
          A home for
          <br />
          what stays
          <br />
          with you.
        </h1>
        <p>
          Capture useful sources. Read with focus.
          <br />
          Turn a passage into a lasting idea.
        </p>
      </div>
      <form
        onSubmit={async (e) => {
          e.preventDefault();
          setBusy(true);
          setError("");
          const data = Object.fromEntries(new FormData(e.currentTarget));
          try {
            const r = await api<{ user: User }>(
              "auth/" + (register ? "register" : "login"),
              "POST",
              { ...data, client: "web" },
            );
            onSuccess(r.user);
          } catch (e) {
            setError((e as Error).message);
          } finally {
            setBusy(false);
          }
        }}
      >
        <p className="eyebrow">YOUR PERSONAL LIBRARY</p>
        <h2>{register ? "Create your workspace" : "Welcome back"}</h2>
        {register && (
          <label>
            Name
            <input name="name" required autoComplete="name" />
          </label>
        )}
        <label>
          Email
          <input name="email" type="email" required autoComplete="email" />
        </label>
        <label>
          Password
          <input
            name="password"
            type="password"
            required
            minLength={register ? 12 : 1}
            autoComplete={register ? "new-password" : "current-password"}
          />
        </label>
        {register && (
          <>
            <small>
              At least 12 characters, including letters and numbers.
            </small>
            <label>
              Confirm password
              <input
                name="password_confirmation"
                type="password"
                required
                autoComplete="new-password"
              />
            </label>
          </>
        )}
        {error && (
          <p role="alert" className="error">
            {error}
          </p>
        )}
        <button className="primary" disabled={busy}>
          {busy ? "Please wait…" : register ? "Create account" : "Sign in"}
        </button>
        <button
          type="button"
          className="text-button"
          onClick={() => setRegister(!register)}
        >
          {register
            ? "Already have an account? Sign in"
            : "New here? Create an account"}
        </button>
      </form>
    </div>
  );
}
function Capture({
  collections,
  busy,
  onSave,
  onClose,
}: {
  collections: Group[];
  busy: boolean;
  onSave: (d: unknown) => void;
  onClose: () => void;
}) {
  return (
    <div className="modal-backdrop">
      <form
        className="modal"
        role="dialog"
        aria-modal="true"
        aria-label="Save a link"
        onSubmit={(e) => {
          e.preventDefault();
          const f = new FormData(e.currentTarget);
          onSave({
            url: f.get("url"),
            title: f.get("title") || undefined,
            collection_ids: f.get("collection")
              ? [Number(f.get("collection"))]
              : [],
            tags: String(f.get("tags") || "")
              .split(",")
              .map((s) => s.trim())
              .filter(Boolean),
          });
        }}
      >
        <button
          className="close"
          type="button"
          aria-label="Close"
          onClick={onClose}
        >
          ×
        </button>
        <p className="eyebrow">CAPTURE SOMETHING USEFUL</p>
        <h2>Save it for a quieter moment.</h2>
        <label>
          Article URL
          <input
            name="url"
            type="url"
            placeholder="https://…"
            required
            autoFocus
          />
        </label>
        <label>
          Title (optional)
          <input name="title" maxLength={255} />
        </label>
        <label>
          Collection
          <select name="collection">
            <option value="">Choose later</option>
            {collections.map((c) => (
              <option value={c.id} key={c.id}>
                {c.name}
              </option>
            ))}
          </select>
        </label>
        <label>
          Tags
          <input name="tags" placeholder="research, inspiration" />
        </label>
        <p className="subtle">
          The link is saved first. Readable content is prepared in the
          background.
        </p>
        <button className="primary" disabled={busy}>
          {busy ? "Saving…" : "Save to inbox"}
        </button>
      </form>
    </div>
  );
}
function Notes({
  notes,
  save,
  remove,
}: {
  notes: Note[];
  save: (n: Note | null, body: string, title: string) => Promise<void>;
  remove: (n: Note) => void;
}) {
  const [edit, setEdit] = useState<Note | null>(null),
    [body, setBody] = useState(""),
    [title, setTitle] = useState("");
  return (
    <div>
      <form
        className="note-editor"
        onSubmit={async (e) => {
          e.preventDefault();
          await save(edit, body, title);
        }}
      >
        <input
          aria-label="Note title"
          placeholder="Give your idea a title"
          value={title}
          onChange={(e) => setTitle(e.target.value)}
        />
        <textarea
          aria-label="Note text"
          placeholder="What would you like to remember?"
          value={body}
          onChange={(e) => setBody(e.target.value)}
          required
        />
        <button className="primary">
          {edit ? "Save edit" : "Create note"}
        </button>
        {edit && (
          <button
            type="button"
            onClick={() => {
              setEdit(null);
              setBody("");
              setTitle("");
            }}
          >
            New note
          </button>
        )}
      </form>
      {notes.map((n) => (
        <div className="note-card" key={n.id}>
          <h3>{n.title || "Untitled note"}</h3>
          <p>{n.body}</p>
          <button
            onClick={() => {
              setEdit(n);
              setBody(n.body);
              setTitle(n.title || "");
            }}
          >
            Edit
          </button>
          <button onClick={() => remove(n)}>Delete</button>
        </div>
      ))}
    </div>
  );
}
function Groups({
  groups,
  kind,
  onRefresh,
  onError,
  open,
}: {
  groups: Group[];
  kind: "collections" | "tags";
  onRefresh: () => Promise<void>;
  onError: (s: string) => void;
  open: (id: number) => void;
}) {
  const [name, setName] = useState("");
  return (
    <div>
      <form
        className="filters"
        onSubmit={async (e) => {
          e.preventDefault();
          try {
            await api(kind, "POST", { name });
            await onRefresh();
            setName("");
          } catch (e) {
            onError((e as Error).message);
          }
        }}
      >
        <input
          aria-label="Name"
          value={name}
          onChange={(e) => setName(e.target.value)}
          required
          maxLength={100}
          placeholder={"New " + (kind === "tags" ? "tag" : "collection")}
        />
        <button className="primary">Create</button>
      </form>
      {groups.map((g) => (
        <div className="group-row" key={g.id}>
          <button onClick={() => open(g.id)}>
            {kind === "tags" ? "#" : "▱"} {g.name} →
          </button>
          {kind === "collections" && (
            <button
              onClick={async () => {
                try {
                  await api(kind + "/" + g.id, "DELETE");
                  await onRefresh();
                } catch (e) {
                  onError((e as Error).message);
                }
              }}
            >
              Delete
            </button>
          )}
        </div>
      ))}
    </div>
  );
}
function Settings({
  user,
  onUpdate,
  onDelete,
  onError,
}: {
  user: User;
  onUpdate: (u: User) => void;
  onDelete: () => void;
  onError: (s: string) => void;
}) {
  const [password, setPassword] = useState("");
  return (
    <section className="settings">
      <h2>Cloud subscription</h2>
      <p>{user.entitlement.kind} access until {user.entitlement.ends_at}. {user.entitlement.cancel_at_period_end ? "Renewal is canceled." : "Canceling renewal keeps access until this date."} Cloud recovery lasts 90 days after expiry; your mobile cache stays local.</p>
      {user.entitlement.provider==="stripe" ? <button onClick={async()=>{try{const portal=await api<{url:string}>("billing/portal","POST");window.location.assign(portal.url);}catch(e){onError((e as Error).message);}}}>Manage / cancel subscription</button> : user.entitlement.provider==="revenuecat" ? <p>Manage your subscription in the mobile app’s App Store settings.</p> : user.entitlement.manage_url ? <a href={user.entitlement.manage_url}>Manage subscription</a> : <button onClick={async()=>{try{await api("subscription/cancel","POST");onUpdate(await api<User>("me"));}catch(e){onError((e as Error).message);}}}>Cancel renewal</button>}
      <h2>Privacy and AI</h2>
      <p>
        Your content is private to your account. The service processes readable
        content for extraction and search. Storage encryption does not provide
        end-to-end encryption.
      </p>
      <label className="checkbox">
        <input
          type="checkbox"
          checked={user.ai_consent}
          onChange={async (e) => {
            try {
              onUpdate(
                await api<User>("me", "PATCH", {
                  ai_consent: e.target.checked,
                }),
              );
            } catch (e) {
              onError((e as Error).message);
            }
          }}
        />
        Allow sending selected source passages to the configured AI provider
        when I request an answer or summary.
      </label>
      <h2>Your data</h2>
      <a className="button" href="/api/v1/export" download>
        Export sources, notes, and conversations
      </a>
      <p>Original uploaded files can be downloaded from each source reader.</p>
      <h2>Delete account</h2>
      <p>
        This permanently removes your account, saved files, annotations, and
        conversations. Encrypted backups expire under the deployment retention
        policy.
      </p>
      <form
        onSubmit={async (e) => {
          e.preventDefault();
          if (!confirm("Permanently delete your account and all saved data?"))
            return;
          try {
            await api("me", "DELETE", { password });
            onDelete();
          } catch (e) {
            onError((e as Error).message);
          }
        }}
      >
        <input
          aria-label="Confirm current password"
          type="password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          required
          placeholder="Current password"
          autoComplete="current-password"
        />
        <button className="danger">Delete my account</button>
      </form>
    </section>
  );
}
function Reader({
  document: d,
  notes,
  highlights,
  collections,
  onBack,
  onRefresh,
  onError,
  onUpdate,
}: {
  document: Document;
  notes: Note[];
  highlights: Highlight[];
  collections: Group[];
  onBack: () => void;
  onRefresh: () => Promise<void>;
  onError: (s: string) => void;
  onUpdate: (d: Document) => void;
}) {
  const [size, setSize] = useState(19),
    [spacing, setSpacing] = useState(1.8),
    [theme, setTheme] = useState("paper"),
    [tab, setTab] = useState("Notes"),
    [note, setNote] = useState(""),
    [question, setQuestion] = useState(""),
    [answer, setAnswer] = useState<Answer | null>(null),
    [busy, setBusy] = useState(false),
    [progress, setProgress] = useState<Progress>({
      version: 0,
      progress_value: 0,
    }),
    [selection, setSelection] = useState<{
      text: string;
      passage_id: string;
      start: number;
      end: number;
    } | null>(null);
  const article = useRef<HTMLDivElement>(null);
  useEffect(() => {
    api<Progress>(`documents/${d.id}/progress`)
      .then((p) => {
        setProgress(p);
        const id = p.position_data_json?.passage_id;
        if (id)
          setTimeout(
            () => window.document.getElementById(id)?.scrollIntoView(),
            100,
          );
      })
      .catch((e) => onError(e.message));
  }, [d.id, onError]);
  async function action(fn: () => Promise<void>) {
    setBusy(true);
    try {
      await fn();
    } catch (e) {
      onError((e as Error).message);
    } finally {
      setBusy(false);
    }
  }
  async function mark(passage_id: string, value: number) {
    await action(async () => {
      const p = await api<Progress>(`documents/${d.id}/progress`, "PUT", {
        version: progress.version,
        progress_value: value,
        position_data_json: { passage_id },
      });
      setProgress(p);
      await onRefresh();
    });
  }
  function select() {
    const s = window.getSelection();
    if (!s || s.isCollapsed) {
      setSelection(null);
      return;
    }
    const range = s.getRangeAt(0);
    const parent =
      range.startContainer.parentElement?.closest("[data-passage]");
    if (!parent || !parent.contains(range.endContainer)) return;
    const preceding = range.cloneRange();
    preceding.selectNodeContents(parent);
    preceding.setEnd(range.startContainer, range.startOffset);
    const start = [...preceding.toString()].length;
    const text = s.toString();
    setSelection({
      text,
      passage_id: parent.getAttribute("data-passage")!,
      start,
      end: start + [...text].length,
    });
  }
  return (
    <div className={"reader-layout " + theme}>
      <div className="reader-main">
        <div className="reader-toolbar">
          <button onClick={onBack}>← Library</button>
          <div>
            <label>
              Size{" "}
              <input
                aria-label="Font size"
                type="range"
                min="15"
                max="28"
                value={size}
                onChange={(e) => setSize(Number(e.target.value))}
              />
            </label>
            <select
              aria-label="Line spacing"
              value={spacing}
              onChange={(e) => setSpacing(Number(e.target.value))}
            >
              <option value={1.5}>Compact</option>
              <option value={1.8}>Comfortable</option>
              <option value={2.2}>Spacious</option>
            </select>
            <select
              aria-label="Reader theme"
              value={theme}
              onChange={(e) => setTheme(e.target.value)}
            >
              <option value="paper">Paper</option>
              <option value="light">Light</option>
              <option value="dark">Dark</option>
            </select>
          </div>
        </div>
        <article
          ref={article}
          onMouseUp={select}
          style={{ fontSize: size, lineHeight: spacing }}
        >
          <p className="eyebrow">
            {d.publisher || d.type} {d.author && " / " + d.author}
          </p>
          <h1>{d.title}</h1>
          <div className="source-line">
            <Status document={d} />
            {d.original_url && (
              <a href={d.original_url} target="_blank" rel="noreferrer">
                Open original ↗
              </a>
            )}
          </div>
          {d.type === "pdf" && (
            <iframe
              className="pdf-view"
              title={d.title}
              src={`/api/v1/documents/${d.id}/file`}
            />
          )}{" "}
          {["queued", "processing"].includes(d.extraction_status) && (
            <p className="notice">
              Your source is saved. We’re preparing the readable version…
            </p>
          )}
          {["failed", "unsupported", "partial"].includes(
            d.extraction_status,
          ) && (
            <div className="notice">
              <p>
                {d.extraction_status === "partial"
                  ? "Some content was recovered."
                  : "Readable content could not be retrieved."}{" "}
                {d.extraction_error_code?.replaceAll("_", " ")}
              </p>
              <button
                onClick={() =>
                  action(async () => {
                    await api(`documents/${d.id}/retry-extraction`, "POST");
                    await onRefresh();
                  })
                }
              >
                Retry extraction
              </button>
            </div>
          )}
          {selection && (
            <div className="selection-action">
              <span>“{selection.text.slice(0, 60)}”</span>
              <button
                className="primary"
                disabled={busy}
                onClick={() =>
                  action(async () => {
                    await api(`documents/${d.id}/highlights`, "POST", {
                      selected_text: selection.text,
                      locator_json: {
                        passage_id: selection.passage_id,
                        start: selection.start,
                        end: selection.end,
                      },
                      color: "yellow",
                    });
                    setSelection(null);
                    window.getSelection()?.removeAllRanges();
                    await onRefresh();
                  })
                }
              >
                Highlight
              </button>
            </div>
          )}
          {d.passages?.map((p, i) => {
            const Tag = /^h[1-4]$/.test(p.type)
              ? "h2"
              : p.type === "blockquote"
                ? "blockquote"
                : "p";
            const marked = highlights.filter(
              (h) => h.locator_json.passage_id === p.id,
            );
            return (
              <section id={p.id} className="passage" key={p.id}>
                <Tag data-passage={p.id}>
                  {renderHighlights(p.text, marked)}
                </Tag>
                {p.links?.map((l, j) => (
                  <a
                    className="source-link"
                    href={l.url}
                    target="_blank"
                    rel="noreferrer"
                    key={j}
                  >
                    {l.text} ↗
                  </a>
                ))}
                <button
                  className="passage-progress"
                  aria-label={"Resume here: passage " + (i + 1)}
                  onClick={() =>
                    mark(p.id, (i + 1) / (d.passages?.length || 1))
                  }
                >
                  Bookmark this position
                </button>
              </section>
            );
          })}
          <button
            onClick={() => mark(d.passages?.at(-1)?.id || "p0", 1)}
            disabled={busy || !d.passages?.length}
          >
            Mark complete
          </button>
          <p className="subtle">
            Reading progress: {Math.round(progress.progress_value * 100)}%
          </p>
        </article>
      </div>
      <aside className="context">
        <div className="context-tabs">
          {["Notes", "Highlights", "AI", "Organize"].map((t) => (
            <button
              className={tab === t ? "active" : ""}
              onClick={() => setTab(t)}
              key={t}
            >
              {t}
            </button>
          ))}
        </div>
        {tab === "Notes" && (
          <>
            <h3>Keep your thoughts close.</h3>
            <form
              onSubmit={(e) => {
                e.preventDefault();
                action(async () => {
                  await api("notes", "POST", { body: note, document_id: d.id });
                  setNote("");
                  await onRefresh();
                });
              }}
            >
              <textarea
                aria-label="Source note"
                value={note}
                onChange={(e) => setNote(e.target.value)}
                placeholder="What stands out to you?"
                required
              />
              <button className="primary" disabled={busy}>
                Save note
              </button>
            </form>
            {notes.map((n) => (
              <div className="context-note" key={n.id}>
                <p>{n.body}</p>
                <button
                  onClick={() =>
                    action(async () => {
                      await api(`notes/${n.id}`, "DELETE");
                      await onRefresh();
                    })
                  }
                >
                  Delete
                </button>
              </div>
            ))}
          </>
        )}
        {tab === "Highlights" && (
          <>
            {highlights.map((h) => (
              <div className="context-note" key={h.id}>
                <button
                  onClick={() =>
                    window.document
                      .getElementById(h.locator_json.passage_id)
                      ?.scrollIntoView({ behavior: "smooth" })
                  }
                >
                  <mark>{h.selected_text}</mark>
                </button>
                <textarea
                  aria-label="Highlight note"
                  defaultValue={h.note_text || ""}
                  onBlur={(e) => {
                    if (e.target.value !== h.note_text)
                      action(async () => {
                        await api(`highlights/${h.id}`, "PATCH", {
                          version: h.version,
                          note_text: e.target.value,
                        });
                        await onRefresh();
                      });
                  }}
                />
                <button
                  onClick={() =>
                    action(async () => {
                      await api(`highlights/${h.id}`, "DELETE");
                      await onRefresh();
                    })
                  }
                >
                  Delete
                </button>
                {h.locator_json.content_hash !== d.content_hash && (
                  <small>Source changed; verify this passage.</small>
                )}
              </div>
            ))}
            {!highlights.length && (
              <p className="subtle">
                Select text in one passage, then choose Highlight.
              </p>
            )}
          </>
        )}
        {tab === "Organize" && (
          <>
            <h3>Collections</h3>
            {collections.map((c) => (
              <label className="checkbox" key={c.id}>
                <input
                  type="checkbox"
                  checked={d.collections?.some((x) => x.id === c.id) || false}
                  onChange={(e) =>
                    action(async () => {
                      const ids = d.collections?.map((x) => x.id) || [];
                      onUpdate(
                        await api<Document>(`documents/${d.id}`, "PATCH", {
                          version: d.version,
                          collection_ids: e.target.checked
                            ? [...ids, c.id]
                            : ids.filter((id) => id !== c.id),
                        }),
                      );
                      await onRefresh();
                    })
                  }
                />
                {c.name}
              </label>
            ))}
            <label>
              Tags, separated by commas
              <input
                key={d.tags?.map((t) => t.name).join(",")}
                defaultValue={d.tags?.map((t) => t.name).join(", ")}
                onBlur={(e) =>
                  action(async () => {
                    onUpdate(
                      await api<Document>(`documents/${d.id}`, "PATCH", {
                        version: d.version,
                        tags: e.target.value
                          .split(",")
                          .map((t) => t.trim())
                          .filter(Boolean),
                      }),
                    );
                    await onRefresh();
                  })
                }
              />
            </label>
            <a
              href={`/api/v1/documents/${d.id}/file`}
              download
              hidden={!d.has_file}
            >
              Download original file
            </a>
            <button
              className="danger"
              onClick={() => {
                if (confirm("Delete this source?"))
                  action(async () => {
                    await api(`documents/${d.id}`, "DELETE");
                    await onRefresh();
                    onBack();
                  });
              }}
            >
              Delete source
            </button>
          </>
        )}
        {tab === "AI" && (
          <>
            <h3>Think with your source.</h3>
            <p className="subtle">
              AI receives selected source passages when you request it. Enable
              consent in Settings.
            </p>
            <button
              disabled={busy}
              onClick={() =>
                action(async () =>
                  setAnswer(
                    await api<Answer>("ai/summarize", "POST", {
                      document_id: d.id,
                    }),
                  ),
                )
              }
            >
              Summarize source
            </button>
            <form
              onSubmit={(e) => {
                e.preventDefault();
                action(async () => {
                  setAnswer(
                    await api<Answer>("ai/ask", "POST", {
                      document_id: d.id,
                      question,
                      conversation_id: answer?.conversation_id,
                    }),
                  );
                  setQuestion("");
                });
              }}
            >
              <textarea
                aria-label="Question for this source"
                value={question}
                onChange={(e) => setQuestion(e.target.value)}
                placeholder="Ask about this source…"
                required
              />
              <button className="primary" disabled={busy}>
                {busy ? "Thinking…" : "Ask source"}
              </button>
            </form>
            {answer && (
              <div className="ai-answer">
                <p>{answer.message.content}</p>
                {answer.insufficient_evidence && (
                  <small>
                    Available sources do not provide sufficient evidence.
                  </small>
                )}
                {answer.message.citations.map((c, i) => (
                  <button
                    key={i}
                    onClick={() =>
                      window.document
                        .getElementById(c.source_locator_json.passage_id)
                        ?.scrollIntoView({ behavior: "smooth" })
                    }
                  >
                    [{i + 1}] {c.quoted_text}
                  </button>
                ))}
              </div>
            )}
          </>
        )}
      </aside>
    </div>
  );
}
