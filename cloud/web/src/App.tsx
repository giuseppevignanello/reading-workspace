import {
  readPreference,
  writePreference,
  savedTheme,
  readCheckpoint,
  type Theme,
} from "./devicePreferences";
import { attachedNote, draftAuthoredBody } from "./sharedNotes";
import { noteSummary } from "./richNote";
import { NoteBody, NoteEditor } from "./NoteEditor";
import {
  useCallback,
  useEffect,
  useId,
  useMemo,
  useRef,
  useState,
} from "react";
import { api, ApiError } from "./api";
import type {
  Answer,
  Document,
  Group,
  Highlight,
  Note,
  SourceReference,
  Progress,
  User,
} from "./types";
import "./App.css";
import { MultiSourceAi } from "./MultiSourceAi";
import { SubscriptionGate } from "./SubscriptionGate";
import { PremiumLanding } from "./PremiumLanding";
import { renderHighlights } from "./highlights";
import { findOccurrences, initialOccurrences } from "./readerSearch";
function confirmNoteDeletion(note: Note) {
  return window.confirm(
    note.metadata_json?.kind === "draft"
      ? "Delete this writing document? Its source notes will remain available."
      : "Delete this note from its source, reading view and note lists? Documents that use it keep a historical copy. Unsaved changes to this note will be discarded.",
  );
}
function scrollPassageOffset(element: HTMLElement, fraction: number) {
  const container = element.closest("main");
  const offset = element.getBoundingClientRect().height * fraction;
  if (container && container.scrollHeight > container.clientHeight)
    container.scrollTop += offset;
  else window.scrollBy(0, offset);
}
const navigation = [
  "Home",
  "All items",
  "Highlights",
  "Documents",
  "Collections",
  "Tags",
  "Search",
  "AI assistant",
  "Settings",
];
export default function App() {
  const path = window.location.pathname;
  return path === "/premium" || path === "/premium/" ? (
    <PremiumLanding />
  ) : (
    <Workspace />
  );
}
function Workspace() {
  const [theme, setTheme] = useState<Theme>(savedTheme);
  useEffect(() => {
    document.documentElement.dataset.theme = theme;
  }, [theme]);
  function changeTheme(value: Theme) {
    setTheme(value);
    try {
      writePreference("reading.theme", value);
    } catch {
      setError("Could not save theme. This choice applies for this session.");
    }
  }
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
    [externalOpen, setExternalOpen] = useState(false),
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
  const refreshSequence = useRef(0);
  const sessionEpoch = useRef(0);
  const userId = user?.id;
  const changeUser = useCallback(
    (next: User | null) => {
      if (userId) {
        try {
          writePreference(`reading.active:${userId}`, null);
        } catch {
          /* Authorization still clears all in-memory reader state. */
        }
      }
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
    },
    [userId, setUser],
  );
  const refresh = useCallback(async () => {
    if (
      !user?.entitlement?.active ||
      !user.entitlement.ends_at ||
      Date.parse(user.entitlement.ends_at) <= Date.now()
    )
      return;
    const sequence = ++refreshSequence.current;
    const params = new URLSearchParams({ page: String(page), sort });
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
    if (activeSearch && ["Search", "All items"].includes(view)) {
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
  }, [
    page,
    sort,
    view,
    filter,
    collectionFilter,
    tagFilter,
    activeSearch,
    user,
  ]);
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
      .catch((e) => {
        setError(e.message);
        if (e instanceof ApiError && e.status === 402 && user)
          changeUser({
            ...user,
            entitlement: { ...user.entitlement, active: false },
          });
      });
  }, [user, refresh, changeUser]);
  useEffect(() => {
    if (!user?.entitlement?.active) return;
    const timer = setInterval(
      () =>
        refresh().catch((e) => {
          if (e instanceof ApiError && e.status === 402)
            changeUser({
              ...user,
              entitlement: { ...user.entitlement, active: false },
            });
        }),
      5000,
    );
    return () => clearInterval(timer);
  }, [user, refresh, changeUser]);
  useEffect(() => {
    if (!user?.entitlement.active || !user.entitlement.ends_at) return;
    const delay = Math.max(
      0,
      Date.parse(user.entitlement.ends_at) - Date.now(),
    );
    if (delay > 2147483647) return;
    const timer = setTimeout(
      () =>
        changeUser({
          ...user,
          entitlement: { ...user.entitlement, active: false },
        }),
      delay,
    );
    return () => clearTimeout(timer);
  }, [user, changeUser]);
  const restoredFor = useRef<number | null>(null);
  const navigationGeneration = useRef(0);
  const externalLeaveGuard = useRef<(() => boolean) | null>(null);
  const setExternalLeaveGuard = useCallback((guard: (() => boolean) | null) => {
    externalLeaveGuard.current = guard;
  }, []);
  useEffect(() => {
    if (
      !user?.entitlement?.active ||
      !user.entitlement.ends_at ||
      Date.parse(user.entitlement.ends_at) <= Date.now() ||
      restoredFor.current === user.id
    )
      return;
    restoredFor.current = user.id;
    const key = `reading.active:${user.id}`;
    const id = Number(readPreference(key));
    if (!Number.isSafeInteger(id) || id <= 0) return;
    const epoch = sessionEpoch.current;
    const generation = navigationGeneration.current;
    let cancelled = false;
    let settled = false;
    api<Document>(`documents/${id}`)
      .then((source) => {
        if (
          !cancelled &&
          epoch === sessionEpoch.current &&
          generation === navigationGeneration.current
        )
          setSelected(source);
      })
      .catch((e) => {
        if (cancelled || epoch !== sessionEpoch.current) return;
        if (e instanceof ApiError && [403, 404, 410].includes(e.status)) {
          try {
            writePreference(key, null);
          } catch {
            /* Home remains usable. */
          }
        } else
          setError(
            "Could not restore reading session. Reopen the source from your library.",
          );
      })
      .finally(() => {
        settled = true;
      });
    return () => {
      cancelled = true;
      if (!settled) restoredFor.current = null;
    };
  }, [user]);
  function leaveReader() {
    if (externalLeaveGuard.current && !externalLeaveGuard.current())
      return false;
    navigationGeneration.current++;
    if (user) {
      try {
        writePreference(`reading.active:${user.id}`, null);
      } catch {
        setError("Could not clear saved reading session.");
      }
    }
    setSelected(null);
    return true;
  }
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
  async function openDocument(
    d: Document,
    passageId?: string,
    searchQuery?: string,
    searchLocator?: SourceReference["locator_json"],
  ) {
    if (externalLeaveGuard.current && !externalLeaveGuard.current()) return;
    const generation = ++navigationGeneration.current;
    const epoch = sessionEpoch.current;
    try {
      const source = await api<Document>(`documents/${d.id}`);
      if (
        epoch === sessionEpoch.current &&
        generation === navigationGeneration.current
      ) {
        setSelected({
          ...source,
          open_passage_id: passageId,
          open_search_query: searchQuery,
          open_search_locator: searchLocator,
        });
        try {
          writePreference(`reading.active:${user!.id}`, String(source.id));
        } catch {
          setError("Could not save reading session.");
        }
      }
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
  if (!user.entitlement?.active || !user.entitlement.ends_at)
    return <SubscriptionGate user={user} onChange={changeUser} />;
  const displayItems = items.filter(
    (d) =>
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
            leaveReader();
            setView("Home");
            setPage(1);
            setSort("captured_at");
            setFilter("");
            setCollectionFilter(null);
            setTagFilter(null);
            setActiveSearch("");
            setMenu(false);
          }}
        >
          <img className="brand-mark" src="/logo.png" alt="" />
          Quolivra
        </a>

        <nav aria-label="Main navigation">
          {navigation.map((n, i) => (
            <button
              className={view === n && !selected ? "active" : ""}
              key={n}
              aria-current={view === n && !selected ? "page" : undefined}
              onClick={() => {
                setView(n);
                if (n === "Home") setSort("captured_at");
                setPage(1);
                setActiveSearch("");
                setFilter("");
                leaveReader();
                setCollectionFilter(null);
                setTagFilter(null);
                setMenu(false);
                refresh().catch((e) => setError(e.message));
              }}
            >
              <span className="nav-symbol">
                {["⌂", "▦", "▰", "✎", "▱", "#", "⌕", "✧", "⚙"][i]}
              </span>
              {n}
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
              leaveReader();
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
            <button
              aria-label="Toggle light/dark theme"
              onClick={() => changeTheme(theme === "dark" ? "light" : "dark")}
            >
              {theme === "dark" ? "☀ Light" : "☾ Dark"}
            </button>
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
            <button onClick={() => setExternalOpen(true)}>
              ＋ Source without a file
            </button>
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
          selected.type === "external" ? (
            <ExternalNotebook
              key={`${user.id}:${selected.id}`}
              source={selected}
              notes={notes.filter((n) => n.document_id === selected.id)}
              drafts={notes.filter((n) => n.metadata_json?.kind === "draft")}
              onBack={() => leaveReader()}
              onRefresh={refresh}
              setLeaveGuard={setExternalLeaveGuard}
            />
          ) : (
            <Reader
              key={`${user.id}:${selected.id}`}
              theme={theme}
              onTheme={changeTheme}
              checkpointKey={`reading.position:${user.id}:${selected.id}`}
              document={selected}
              notes={notes.filter((n) => n.document_id === selected.id)}
              highlights={highlights.filter(
                (h) => h.document_id === selected.id,
              )}
              collections={collections}
              drafts={notes.filter((n) => n.metadata_json?.kind === "draft")}
              onBack={() => leaveReader()}
              onRefresh={refresh}
              onError={setError}
              onUpdate={setSelected}
            />
          )
        ) : (
          <div className="page">
            <div className="page-heading">
              <h1>{view === "Home" ? "Your reading space" : view}</h1>
              {view === "Home" && (
                <button
                  className="text-button"
                  onClick={() => setView("Search")}
                >
                  ⌕ Search
                </button>
              )}
            </div>
            {view === "Home" && (
              <>
                {items.some((d) => d.reading_status === "reading") && (
                  <section
                    aria-label="Continue reading"
                    className="resume-section"
                  >
                    <h2>Continue reading</h2>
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
                    </div>
                  </section>
                )}
                {items.length > 0 && (
                  <div className="section-heading">
                    <h2>Recently saved</h2>
                    <button
                      className="text-button"
                      onClick={() => setView("All items")}
                    >
                      View library →
                    </button>
                  </div>
                )}
              </>
            )}
            {["Home", "All items", "Search", "AI assistant"].includes(view) && (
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
                {view === "AI assistant" && (
                  <MultiSourceAi documents={items} onOpen={openDocument} />
                )}
                <div className="item-list">
                  {displayItems.slice(0, view === "Home" ? 8 : 50).map((d) => (
                    <div className="item-row" key={d.id}>
                      <button
                        className={"document-icon " + d.type}
                        onClick={() =>
                          openDocument(d, undefined, activeSearch || undefined)
                        }
                      >
                        {d.type === "pdf"
                          ? "PDF"
                          : d.type === "external"
                            ? "BOOK"
                            : d.type === "text"
                              ? "TXT"
                              : "↗"}
                      </button>
                      <button
                        className="item-title"
                        onClick={() =>
                          openDocument(d, undefined, activeSearch || undefined)
                        }
                      >
                        <strong>{d.title}</strong>
                        <small>
                          {d.type === "external"
                            ? d.author || "Source without a file"
                            : d.publisher || d.type.replace("_", " ")}{" "}
                          · {new Date(d.captured_at).toLocaleDateString()}{" "}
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
                  <Empty
                    action={() => setCaptureOpen(true)}
                    onExternal={() => setExternalOpen(true)}
                  />
                )}{" "}
                {view !== "Home" && lastPage > 1 && (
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
                      <div key={n.id}>
                        <NoteBody body={n.body} />
                        {n.document_id && (
                          <button
                            onClick={() =>
                              openDocument(
                                { id: n.document_id! } as Document,
                                n.metadata_json?.source_reference?.locator_json
                                  ?.passage_id,
                                activeSearch,
                                n.metadata_json?.source_reference?.locator_json,
                              )
                            }
                          >
                            Open matching source
                          </button>
                        )}
                      </div>
                    ))}
                    <h2>Matching highlights</h2>
                    {searchHighlights.map((h) => (
                      <blockquote key={h.id}>
                        {h.selected_text}
                        <button
                          onClick={() =>
                            openDocument(
                              { id: h.document_id } as Document,
                              h.locator_json.passage_id,
                              activeSearch,
                              h.locator_json,
                            )
                          }
                        >
                          Open matching source
                        </button>
                      </blockquote>
                    ))}
                  </>
                )}
              </>
            )}
            {view === "Documents" && (
              <Notes
                notes={notes}
                sources={items}
                duplicate={async (note, draft, index) => {
                  const result = await api<{ note: Note }>(
                    `notes/${note.id}/duplicate`,
                    "POST",
                    {
                      version: note.version,
                      ...(draft
                        ? {
                            draft_id: draft.id,
                            draft_version: draft.version,
                            reference_index: index,
                          }
                        : {}),
                    },
                  );
                  await refresh();
                  return result.note;
                }}
                openSource={(id, passage) =>
                  void openDocument({ id } as Document, passage)
                }
                append={async (draft, note) => {
                  await api(`notes/${draft.id}/entries`, "POST", {
                    version: draft.version,
                    note_id: note.id,
                  });
                  await refresh();
                }}
                save={async (n, body, title) => {
                  try {
                    const saved = await api<Note>(
                      n ? `notes/${n.id}` : "notes",
                      n ? "PATCH" : "POST",
                      {
                        body,
                        ...(!n || n.metadata_json?.kind === "draft"
                          ? { title }
                          : {}),
                        ...(n ? { version: n.version } : { kind: "draft" }),
                      },
                    );
                    await refresh();
                    return saved;
                  } catch (e) {
                    setError((e as Error).message);
                    return undefined;
                  }
                }}
                remove={async (n) => {
                  await api(`notes/${n.id}`, "DELETE");
                  await refresh();
                }}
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
            {view === "Home" &&
              notes.some((n) => n.metadata_json?.kind !== "draft") && (
                <section className="recent-notes" aria-label="Recent notes">
                  <div className="section-heading">
                    <h2>Recent notes</h2>
                    <button
                      className="text-button"
                      onClick={() => setView("Documents")}
                    >
                      View documents →
                    </button>
                  </div>
                  <div className="note-previews">
                    {notes
                      .filter((n) => n.metadata_json?.kind !== "draft")
                      .slice(0, 3)
                      .map((n) => (
                        <button
                          key={n.id}
                          className="note-preview"
                          aria-label={`View note in Documents: ${n.title || noteSummary(n.body, 80) || "Empty note"}`}
                          onClick={() => setView("Documents")}
                        >
                          <strong>
                            {n.title ||
                              items.find((d) => d.id === n.document_id)
                                ?.title ||
                              "Note"}
                          </strong>
                          <span>{noteSummary(n.body, 140)}</span>
                          <small>Open documents →</small>
                        </button>
                      ))}
                  </div>
                </section>
              )}
          </div>
        )}
      </main>
      {externalOpen && (
        <ExternalSourceForm
          onClose={() => setExternalOpen(false)}
          onCreated={(source) => {
            setExternalOpen(false);
            if (!externalLeaveGuard.current || externalLeaveGuard.current())
              setSelected(source);
            void refresh().catch((e) => setError(e.message));
          }}
        />
      )}
      {captureOpen && (
        <Capture
          collections={collections}
          busy={busy}
          onClose={() => setCaptureOpen(false)}
          onSave={(data) =>
            run(async () => {
              await api("captures", "POST", data);
              await refresh();
              setView("All items");
              leaveReader();
              setCaptureOpen(false);
            })
          }
        />
      )}
    </div>
  );
}
function Status({ document: d }: { document: Document }) {
  if (d.type === "external")
    return <span className="status external">Source without a file</span>;
  return (
    <span className={"status " + d.extraction_status}>
      {["ready", "partial"].includes(d.extraction_status ?? "")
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
      {d.extraction_status !== "ready" && <Status document={d} />}
      <span className="card-arrow" aria-hidden="true">
        Resume →
      </span>
    </button>
  );
}
function Empty({
  action,
  onExternal,
}: {
  action: () => void;
  onExternal: () => void;
}) {
  return (
    <div className="empty">
      <span>▤</span>
      <h2>Your library starts here</h2>
      <p>Save a link, import a PDF, EPUB or text file, or add a paper book.</p>
      <button className="primary" onClick={action}>
        Save a link
      </button>
      <button onClick={onExternal}>Add a source without a file</button>
    </div>
  );
}
function Auth({ onSuccess }: { onSuccess: (u: User) => void }) {
  const [register, setRegister] = useState(
      () =>
        new URLSearchParams(window.location.search).get("auth") === "register",
    ),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  return (
    <div className="auth">
      <div className="auth-story">
        <img className="brand-mark" src="/logo.png" alt="" />
        <p className="eyebrow">QUOLIVRA</p>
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
        <a href="/premium">Explore Quolivra Premium</a>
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
          {busy ? "Saving…" : "Save to library"}
        </button>
      </form>
    </div>
  );
}
function ReferenceLink({
  reference,
  onOpenSource,
}: {
  reference: SourceReference;
  onOpenSource?: () => void;
}) {
  const [expanded, setExpanded] = useState(false);
  const detailsId = useId();
  return (
    <div className="note-reference">
      <button
        type="button"
        aria-expanded={expanded}
        aria-controls={detailsId}
        onClick={() => setExpanded(!expanded)}
      >
        See reference
      </button>
      {expanded && (
        <div id={detailsId}>
          <strong>{reference.title}</strong>
          {reference.kind === "external" && (
            <p className="reference-bibliography">
              {[reference.author, reference.citation, reference.location]
                .filter(Boolean)
                .join(" · ")}
            </p>
          )}
          {reference.quoted_text && (
            <blockquote>{reference.quoted_text}</blockquote>
          )}
          {onOpenSource && (
            <button type="button" onClick={onOpenSource}>
              {reference.kind === "external"
                ? "Open notebook"
                : "Go to passage"}
            </button>
          )}
          {reference.original_url &&
            /^https?:\/\//i.test(reference.original_url) && (
              <a href={reference.original_url} target="_blank" rel="noreferrer">
                Open original
              </a>
            )}
        </div>
      )}
    </div>
  );
}
function Reference({
  note,
  notes = [],
  openSource,
}: {
  note: Note;
  notes?: Note[];
  openSource?: (id: number, passage?: string) => void;
}) {
  const refs =
    note.metadata_json?.references ??
    (note.metadata_json?.source_reference
      ? [note.metadata_json.source_reference]
      : note.document_id
        ? [{ title: "Source reference" }]
        : []);
  return (
    <>
      {refs.map((ref, i) => {
        const source =
          note.metadata_json?.kind === "draft"
            ? attachedNote(ref, notes)
            : note;
        const reference = source?.metadata_json?.source_reference ?? ref;
        return (
          <ReferenceLink
            key={i}
            reference={reference}
            onOpenSource={
              source?.document_id && openSource
                ? () =>
                    openSource(
                      source.document_id!,
                      reference.locator_json?.passage_id,
                    )
                : undefined
            }
          />
        );
      })}
    </>
  );
}
function AddToDraft({
  note,
  drafts,
  append,
  ensureSaved,
  disabled = false,
}: {
  note?: Note | null;
  drafts: Note[];
  append: (draft: Note, note: Note) => Promise<void>;
  ensureSaved?: () => Promise<Note>;
  disabled?: boolean;
}) {
  const [target, setTarget] = useState(""),
    [saving, setSaving] = useState(false),
    [status, setStatus] = useState(""),
    [title, setTitle] = useState(""),
    [created, setCreated] = useState<Note | null>(null);
  const destinations =
    created && !drafts.some((d) => d.id === created.id)
      ? [...drafts, created]
      : drafts;
  return (
    <div className="note-destinations">
      <label>
        Add this note to a document
        <select
          aria-label="Destination draft"
          value={target}
          disabled={saving || disabled}
          onChange={(e) => {
            setTarget(e.target.value);
            setStatus("");
          }}
        >
          <option value="">Choose a document…</option>
          <option value="new">Create a new document…</option>
          {destinations.map((d) => (
            <option key={d.id} value={d.id}>
              {d.title || "Untitled document"}
            </option>
          ))}
        </select>
      </label>
      {target === "new" && (
        <input
          aria-label="New document title"
          placeholder="Document title"
          value={title}
          maxLength={255}
          disabled={saving}
          onChange={(e) => setTitle(e.target.value)}
        />
      )}
      <button
        type="button"
        disabled={
          disabled || !target || saving || (target === "new" && !title.trim())
        }
        onClick={async () => {
          setSaving(true);
          setStatus("");
          try {
            const source = ensureSaved ? await ensureSaved() : note;
            if (!source) throw new Error("Save the note first.");
            let draft = destinations.find((d) => d.id === Number(target));
            if (target === "new") {
              draft = await api<Note>("notes", "POST", {
                kind: "draft",
                body: "",
                title: title.trim(),
              });
              setCreated(draft);
              setTarget(String(draft.id));
            }
            if (!draft) throw new Error("Choose a document.");
            await append(draft, source);
            setStatus("Added to document");
          } catch (e) {
            setStatus((e as Error).message);
          } finally {
            setSaving(false);
          }
        }}
      >
        {saving
          ? "Adding…"
          : target === "new"
            ? "Create document and add note"
            : "Add to draft"}
      </button>
      <span role="status">{status}</span>
    </div>
  );
}
function Notes({
  notes,
  sources,
  save,
  remove,
  append,
  openSource,
  duplicate,
}: {
  duplicate: (note: Note, draft?: Note, index?: number) => Promise<Note>;
  notes: Note[];
  sources: Document[];
  openSource: (id: number, passage?: string) => void;
  save: (
    n: Note | null,
    body: string,
    title: string,
  ) => Promise<Note | undefined>;
  remove: (n: Note) => Promise<void>;
  append: (draft: Note, note: Note) => Promise<void>;
}) {
  const [edit, setEdit] = useState<Note | null>(null),
    [body, setBody] = useState(""),
    [title, setTitle] = useState(""),
    [saving, setSaving] = useState(false);
  const [noteError, setNoteError] = useState("");
  function beginEdit(n: Note) {
    setNoteError("");
    setEdit(n);
    setBody(n.metadata_json?.kind === "draft" ? draftAuthoredBody(n) : n.body);
    setTitle(n.title || "");
  }
  async function clone(n: Note, draft?: Note, index?: number) {
    setSaving(true);
    setNoteError("");
    try {
      beginEdit(await duplicate(n, draft, index));
    } catch (e) {
      setNoteError((e as Error).message);
    } finally {
      setSaving(false);
    }
  }
  async function deleteNote(n: Note) {
    if (saving || !confirmNoteDeletion(n)) return;
    setSaving(true);
    setNoteError("");
    try {
      await remove(n);
      if (edit?.id === n.id) {
        setEdit(null);
        setBody("");
        setTitle("");
      }
    } catch (e) {
      setNoteError((e as Error).message);
    } finally {
      setSaving(false);
    }
  }
  const drafts = notes.filter((n) => n.metadata_json?.kind === "draft");
  const sourceIds = [
    ...new Set([
      ...sources.filter((d) => d.type === "external").map((d) => d.id),
      ...notes.filter((n) => n.document_id).map((n) => n.document_id!),
    ]),
  ];
  const card = (n: Note) => (
    <div className="note-card" key={n.id}>
      <h3>
        {n.title ||
          (n.metadata_json?.kind === "draft"
            ? "Untitled document"
            : n.metadata_json?.source_reference?.kind === "external"
              ? "Source note"
              : "Passage note")}
      </h3>
      <NoteBody
        body={n.metadata_json?.kind === "draft" ? draftAuthoredBody(n) : n.body}
      />
      {n.metadata_json?.kind === "draft" ? (
        (n.metadata_json.references ?? []).map((ref, index) => {
          const shared = attachedNote(ref, notes);
          return (
            <div key={index} className="note-card">
              <NoteBody body={shared?.body ?? ref.note_body ?? ""} />
              <Reference
                note={
                  shared ?? { ...n, metadata_json: { source_reference: ref } }
                }
                openSource={openSource}
              />
              {shared ? (
                <>
                  <button disabled={saving} onClick={() => beginEdit(shared)}>
                    Edit note
                  </button>
                  <button
                    disabled={saving}
                    onClick={() => void clone(shared, n, index)}
                  >
                    Duplicate for this document
                  </button>
                </>
              ) : (
                <p>Historical copy — source note unavailable or ambiguous.</p>
              )}
            </div>
          );
        })
      ) : (
        <Reference note={n} openSource={openSource} />
      )}
      <button
        disabled={saving}
        onClick={() => {
          beginEdit(n);
        }}
      >
        Edit
      </button>
      {n.metadata_json?.kind !== "draft" && (
        <button disabled={saving} onClick={() => void clone(n)}>
          Duplicate note
        </button>
      )}
      <button disabled={saving} onClick={() => void deleteNote(n)}>
        {n.metadata_json?.kind === "draft" ? "Delete document" : "Delete note"}
      </button>
      {n.document_id && <AddToDraft note={n} drafts={drafts} append={append} />}
    </div>
  );
  return (
    <div>
      <button
        className="primary"
        disabled={saving}
        onClick={async () => {
          setSaving(true);
          try {
            const saved = await save(null, "", "Untitled document");
            if (saved) {
              setEdit(saved);
              setBody(saved.body);
              setTitle(saved.title || "");
            }
          } finally {
            setSaving(false);
          }
        }}
      >
        Create empty document
      </button>
      {noteError && <p role="alert">{noteError}</p>}
      {edit && (
        <form
          className="note-editor"
          onSubmit={async (e) => {
            e.preventDefault();
            setSaving(true);
            try {
              const saved = await save(edit, body, title);
              if (saved) setEdit(saved);
            } finally {
              setSaving(false);
            }
          }}
        >
          {edit.metadata_json?.kind === "draft" ? (
            <input
              aria-label="Document title"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
            />
          ) : (
            <p>Changes update this note in every attached document.</p>
          )}
          <NoteEditor
            key={edit.id}
            label={
              edit.metadata_json?.kind === "draft"
                ? "Document text"
                : "Note text"
            }
            rows={16}
            value={body}
            onChange={setBody}
            disabled={saving}
            required={edit.metadata_json?.kind !== "draft"}
          />
          <button className="primary" disabled={saving}>
            Save edit
          </button>
          <button type="button" onClick={() => setEdit(null)}>
            Close editor
          </button>
          <button
            type="button"
            disabled={saving}
            onClick={() => void deleteNote(edit)}
          >
            {edit.metadata_json?.kind === "draft"
              ? "Delete document"
              : "Delete note"}
          </button>
          <Reference note={edit} notes={notes} openSource={openSource} />
        </form>
      )}
      <h2>Drafts</h2>
      {drafts.map(card)}
      <h2>Source notebooks</h2>
      <p>
        Notes are collected by source. Open a source to take notes, with or
        without a file.
      </p>
      {sourceIds.map((id) => (
        <section key={id}>
          <h3>
            {sources.find((d) => d.id === id)?.title ||
              notes.find((n) => n.document_id === id)?.metadata_json
                ?.source_reference?.title ||
              `Source ${id}`}{" "}
            — notes
          </h3>
          <button onClick={() => openSource(id)}>Open source</button>
          {notes.filter((n) => n.document_id === id).map(card)}
        </section>
      ))}
      {notes.filter((n) => !n.document_id && n.metadata_json?.kind !== "draft")
        .length > 0 && (
        <>
          <h2>Existing notes</h2>
          {notes
            .filter((n) => !n.document_id && n.metadata_json?.kind !== "draft")
            .map(card)}
        </>
      )}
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
      <p>
        {user.entitlement.kind} access until {user.entitlement.ends_at}.{" "}
        {user.entitlement.cancel_at_period_end
          ? "Renewal is canceled."
          : "Canceling renewal keeps access until this date."}{" "}
        Cloud recovery lasts 90 days after expiry; your mobile cache stays
        local.
      </p>
      {user.entitlement.provider === "stripe" ? (
        <button
          onClick={async () => {
            try {
              const portal = await api<{ url: string }>(
                "billing/portal",
                "POST",
              );
              window.location.assign(portal.url);
            } catch (e) {
              onError((e as Error).message);
            }
          }}
        >
          Manage / cancel subscription
        </button>
      ) : user.entitlement.provider === "revenuecat" ? (
        <p>Manage your subscription in the mobile app’s App Store settings.</p>
      ) : user.entitlement.manage_url ? (
        <a href={user.entitlement.manage_url}>Manage subscription</a>
      ) : (
        <button
          onClick={async () => {
            try {
              await api("subscription/cancel", "POST");
              onUpdate(await api<User>("me"));
            } catch (e) {
              onError((e as Error).message);
            }
          }}
        >
          Cancel renewal
        </button>
      )}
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
  theme,
  onTheme,
  checkpointKey,
  document: d,
  notes,
  highlights,
  collections,
  drafts,
  onBack,
  onRefresh,
  onError,
  onUpdate,
}: {
  theme: Theme;
  onTheme: (theme: Theme) => void;
  checkpointKey: string;
  document: Document;
  notes: Note[];
  highlights: Highlight[];
  collections: Group[];
  drafts: Note[];
  onBack: () => void;
  onRefresh: () => Promise<void>;
  onError: (s: string) => void;
  onUpdate: (d: Document) => void;
}) {
  const [size, setSize] = useState(19),
    [spacing, setSpacing] = useState(1.8),
    [tab, setTab] = useState("Notes"),
    [note, setNote] = useState(""),
    [panelOpen, setPanelOpen] = useState(false),
    [editorError, setEditorError] = useState(""),
    [editing, setEditing] = useState<Note | null>(null),
    [activePassage, setActivePassage] = useState(d.passages?.[0]?.id ?? ""),
    [anchor, setAnchor] = useState<{
      text: string;
      passage_id: string;
      start: number;
      end: number;
    } | null>(null),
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
  const searchNavigationRevision = useRef(0);
  const [findQuery, setFindQuery] = useState(d.open_search_query ?? "");
  const [matchIndex, setMatchIndex] = useState(0);
  const [libraryQuery, setLibraryQuery] = useState(
    Boolean(d.open_search_query),
  );
  const occurrences = useMemo(
    () =>
      libraryQuery
        ? initialOccurrences(d)
        : findOccurrences(d.passages ?? [], findQuery),
    [d, findQuery, libraryQuery],
  );
  const preferred = occurrences.findIndex(
    (m) => m.passageId === d.open_passage_id,
  );
  const selectedMatch =
    occurrences[
      (matchIndex + Math.max(0, preferred)) % (occurrences.length || 1)
    ];
  const article = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (selectedMatch)
      article.current
        ?.querySelector(".search-match")
        ?.scrollIntoView({ block: "center" });
  }, [selectedMatch]);
  const buffers = useRef(new Map<string, string>());
  const anchorKey = (a: typeof anchor) =>
    `new:${a?.passage_id}:${a?.start}:${a?.end}`;
  function keepBuffer() {
    const key = editing ? `edit:${editing.id}` : anchorKey(anchor);
    if (note !== (editing?.body ?? "")) buffers.current.set(key, note);
    else buffers.current.delete(key);
  }
  function currentAnchor() {
    const p = d.passages?.find((p) => p.id === activePassage);
    return (
      selection ??
      (p?.text
        ? {
            text: [...p.text].slice(0, 20000).join(""),
            passage_id: p.id,
            start: 0,
            end: Math.min(20000, [...p.text].length),
          }
        : null)
    );
  }
  const positionReady = useRef(false);
  const currentPosition = useRef<{
    passage_id: string;
    fraction: number;
  } | null>(null);
  useEffect(() => {
    let cancelled = false;
    positionReady.current = false;
    async function restore() {
      const searchRevision = searchNavigationRevision.current;
      let progress: Progress | null = null;
      try {
        progress = await api<Progress>(`documents/${d.id}/progress`);
      } catch (e) {
        if (!cancelled) onError((e as Error).message);
      }
      if (cancelled) return;
      if (progress) setProgress(progress);
      if (searchRevision !== searchNavigationRevision.current) {
        positionReady.current = true;
        return;
      }
      const saved = readCheckpoint(checkpointKey);
      const initialMatches = initialOccurrences({
        passages: d.passages,
        open_search_query: d.open_search_query,
        open_search_locator: d.open_search_locator,
      });
      const initialMatch =
        initialMatches.find((m) => m.passageId === d.open_passage_id) ??
        initialMatches[0];
      const id = [
        initialMatch?.passageId,
        d.open_passage_id,
        saved?.passage_id,
        progress?.position_data_json?.passage_id,
      ].find((id) => id && d.passages?.some((p) => p.id === id));
      if (id) {
        const el = window.document.getElementById(id);
        if (el) {
          const fraction =
            initialMatch || d.open_passage_id
              ? 0
              : id === saved?.passage_id
                ? saved.fraction
                : Math.min(
                    1,
                    Math.max(0, progress?.position_data_json?.fraction ?? 0),
                  );
          (el.querySelector(".search-match") ?? el).scrollIntoView({
            block: initialMatch ? "center" : "start",
          });
          if (fraction > 0) {
            scrollPassageOffset(el, fraction);
          }
          setActivePassage(id);
          currentPosition.current = {
            passage_id: id,
            fraction,
          };
        }
      }
      positionReady.current = true;
    }
    void restore();
    return () => {
      cancelled = true;
      positionReady.current = false;
    };
  }, [
    d.id,
    d.open_passage_id,
    d.open_search_query,
    d.open_search_locator,
    d.passages,
    checkpointKey,
    onError,
  ]);
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    let storageFailed = false;
    function flush() {
      clearTimeout(timer);
      timer = undefined;
      const position = currentPosition.current;
      if (!position) return;
      try {
        writePreference(checkpointKey, JSON.stringify(position));
      } catch {
        if (!storageFailed) onError("Could not save reading position.");
        storageFailed = true;
      }
    }
    function track() {
      if (!positionReady.current) return;
      const passages = d.passages ?? [];
      let closest = passages[0]?.id ?? "";
      let fraction = 0;
      let distance = Infinity;
      const container = article.current?.closest("main");
      const first =
        passages[0] && window.document.getElementById(passages[0].id);
      const inset = first
        ? parseFloat(window.getComputedStyle(first).scrollMarginTop) || 0
        : 0;
      const top =
        inset +
        (container && container.scrollHeight > container.clientHeight
          ? container.getBoundingClientRect().top
          : 0);
      for (const p of passages) {
        const el = window.document.getElementById(p.id);
        if (!el) continue;
        const rect = el.getBoundingClientRect();
        const delta =
          rect.top <= top && rect.bottom > top ? 0 : Math.abs(rect.top - top);
        if (delta < distance) {
          closest = p.id;
          distance = delta;
          fraction =
            rect.height > 0
              ? Math.max(0, Math.min(1, (top - rect.top) / rect.height))
              : 0;
        }
      }
      setActivePassage(closest);
      if (closest) currentPosition.current = { passage_id: closest, fraction };
      timer ??= setTimeout(flush, 600);
    }
    window.addEventListener("scroll", track, true);
    window.addEventListener("resize", track);
    window.addEventListener("pagehide", flush);
    window.document.addEventListener("visibilitychange", flush);
    return () => {
      window.removeEventListener("scroll", track, true);
      window.removeEventListener("resize", track);
      window.removeEventListener("pagehide", flush);
      window.document.removeEventListener("visibilitychange", flush);
      flush();
    };
  }, [d.passages, checkpointKey, onError]);
  function openNotes() {
    keepBuffer();
    const next = currentAnchor();
    setEditing(null);
    setAnchor(next);
    setNote(buffers.current.get(anchorKey(next)) ?? "");
    setEditorError("");
    setTab("Notes");
    setPanelOpen(true);
  }
  function editNote(n: Note) {
    keepBuffer();
    setEditorError("");
    setEditing(n);
    setNote(buffers.current.get(`edit:${n.id}`) ?? n.body);
    setPanelOpen(true);
    setTab("Notes");
  }
  function newNote() {
    if (
      note !== (editing?.body ?? "") &&
      !window.confirm("Discard unsaved note changes?")
    )
      return;
    setEditing(null);
    setNote("");
    const p = d.passages?.find((p) => p.id === activePassage);
    setAnchor(
      selection ??
        (p?.text
          ? {
              text: [...p.text].slice(0, 20000).join(""),
              passage_id: p.id,
              start: 0,
              end: Math.min(20000, [...p.text].length),
            }
          : null),
    );
  }
  const currentNotes = notes.filter(
    (n) =>
      n.metadata_json?.source_reference?.locator_json?.passage_id ===
      activePassage,
  );
  const activeIndex = Math.max(
    0,
    (d.passages ?? []).findIndex((p) => p.id === activePassage),
  );
  const cloudPosition = progress.position_data_json;
  const cloudPassage = d.passages?.find(
    (passage) => passage.id === cloudPosition?.passage_id,
  );
  function navigatePassage(id: string) {
    setActivePassage(id);
    setSelection(null);
    window.getSelection()?.removeAllRanges();
    window.document
      .getElementById(id)
      ?.scrollIntoView({ behavior: "smooth", block: "start" });
  }
  async function action(fn: () => Promise<void>) {
    setBusy(true);
    setEditorError("");
    try {
      await fn();
    } catch (e) {
      setEditorError((e as Error).message);
      onError((e as Error).message);
    } finally {
      setBusy(false);
    }
  }
  async function deleteSourceNote(n: Note) {
    if (busy || !confirmNoteDeletion(n)) return;
    await action(async () => {
      await api(`notes/${n.id}`, "DELETE");
      buffers.current.delete(`edit:${n.id}`);
      if (editing?.id === n.id) {
        setEditing(null);
        setNote("");
      }
      await onRefresh();
    });
  }
  async function saveSourceNote(): Promise<Note> {
    if (!note.trim() || (!editing && !anchor))
      throw new Error("Write a note at a source passage first.");
    if (editing && note === editing.body) return editing;
    setBusy(true);
    try {
      const saved = await api<Note>(
        editing ? `notes/${editing.id}` : "notes",
        editing ? "PATCH" : "POST",
        editing
          ? { body: note, version: editing.version }
          : {
              body: note,
              document_id: d.id,
              selected_text: anchor!.text,
              locator_json: {
                passage_id: anchor!.passage_id,
                start: anchor!.start,
                end: anchor!.end,
              },
            },
      );
      buffers.current.delete(
        editing ? `edit:${editing.id}` : anchorKey(anchor),
      );
      setEditing(saved);
      setNote(saved.body);
      await onRefresh();
      return saved;
    } finally {
      setBusy(false);
    }
  }
  async function mark(passage_id: string, value: number, fraction?: number) {
    await action(async () => {
      const p = await api<Progress>(`documents/${d.id}/progress`, "PUT", {
        version: progress.version,
        progress_value: value,
        position_data_json: { passage_id, fraction },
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
          <button
            disabled={busy || !activePassage || !d.passages?.length}
            onClick={() => {
              const fraction =
                currentPosition.current?.passage_id === activePassage
                  ? currentPosition.current.fraction
                  : 0;
              const value =
                progress.progress_value === 1
                  ? 1
                  : Math.min(
                      (activeIndex + fraction) / d.passages!.length,
                      0.999999,
                    );
              void mark(activePassage, value, fraction);
            }}
          >
            Save cloud position
          </button>
          <button
            className="reader-tools-toggle"
            onClick={() => {
              setPanelOpen(true);
              setTab("Highlights");
            }}
          >
            Reader tools
          </button>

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
              onChange={(e) => onTheme(e.target.value as Theme)}
            >
              <option value="paper">Paper</option>
              <option value="light">Light</option>
              <option value="dark">Dark</option>
            </select>
          </div>
        </div>
        <div className="reader-search" role="search" aria-label="Find in text">
          <label>
            Find in text{" "}
            <input
              aria-label="Search this text"
              value={findQuery}
              onChange={(e) => {
                searchNavigationRevision.current++;
                setFindQuery(e.target.value);
                setMatchIndex(0);
                setLibraryQuery(false);
              }}
            />
          </label>
          <span role="status">
            {findQuery.trim()
              ? occurrences.length
                ? `${((matchIndex + Math.max(0, preferred)) % occurrences.length) + 1} / ${occurrences.length}`
                : "No occurrences found."
              : "Enter a word or phrase."}
          </span>
          <button
            disabled={!occurrences.length}
            onClick={() => {
              searchNavigationRevision.current++;
              setMatchIndex(
                (i) => (i - 1 + occurrences.length) % occurrences.length,
              );
            }}
          >
            Previous match
          </button>
          <button
            disabled={!occurrences.length}
            onClick={() => {
              searchNavigationRevision.current++;
              setMatchIndex((i) => (i + 1) % occurrences.length);
            }}
          >
            Next match
          </button>
          <button
            disabled={!findQuery}
            onClick={() => {
              searchNavigationRevision.current++;
              setFindQuery("");
              setMatchIndex(0);
              setLibraryQuery(false);
            }}
          >
            Clear search
          </button>
        </div>
        <article
          ref={article}
          className={d.type === "pdf" ? "pdf-document" : undefined}
          onMouseUp={select}
          onTouchEnd={select}
          onKeyUp={select}
          style={{ fontSize: size, lineHeight: spacing }}
        >
          <p className="eyebrow">
            {d.publisher || d.type} {d.author && " / " + d.author}
          </p>
          <h1 className="document-title">{d.title}</h1>
          <div className="source-line">
            <Status document={d} />
            {d.original_url && (
              <a href={d.original_url} target="_blank" rel="noreferrer">
                Open original ↗
              </a>
            )}
          </div>
          {d.type === "pdf" && (
            <div className="pdf-original">
              <p className="reader-section-label">Original PDF</p>
              <iframe
                className="pdf-view"
                title={d.title}
                src={`/api/v1/documents/${d.id}/file#view=FitH`}
              />
              <a
                href={`/api/v1/documents/${d.id}/file`}
                target="_blank"
                rel="noreferrer"
              >
                Open PDF in a full window ↗
              </a>
              {!!d.passages?.length && (
                <div className="pdf-text-intro">
                  <h2>Extracted text</h2>
                  <p>
                    Use the original PDF above for its page layout, titles, and
                    figures. Extracted text supports highlights and notes;
                    columns and formatting may differ.
                  </p>
                </div>
              )}
            </div>
          )}{" "}
          {["queued", "processing"].includes(d.extraction_status ?? "") && (
            <p className="notice">
              Your source is saved. We’re preparing the readable version…
            </p>
          )}
          {["failed", "unsupported", "partial"].includes(
            d.extraction_status ?? "",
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
                    const existing = highlights.filter(
                      (h) =>
                        h.locator_json.passage_id === selection.passage_id &&
                        h.locator_json.start === selection.start &&
                        h.locator_json.end === selection.end &&
                        h.selected_text === selection.text,
                    );
                    if (existing.length) {
                      for (const h of existing)
                        await api(`highlights/${h.id}`, "DELETE");
                    } else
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
                {highlights.some(
                  (h) =>
                    h.locator_json.passage_id === selection.passage_id &&
                    h.locator_json.start === selection.start &&
                    h.locator_json.end === selection.end &&
                    h.selected_text === selection.text,
                )
                  ? "Remove highlight"
                  : "Highlight"}
              </button>
              <button onClick={openNotes}>Add passage note</button>
            </div>
          )}
          {d.passages?.map((p) => {
            const Tag =
              (
                {
                  h1: "h2",
                  h2: "h3",
                  h3: "h4",
                  h4: "h5",
                  h5: "h6",
                  h6: "h6",
                } as Record<string, "h2" | "h3" | "h4" | "h5" | "h6">
              )[p.type] ?? (p.type === "blockquote" ? "blockquote" : "p");
            /* Preserve source text and passage IDs for annotation offsets. */
            const marked = highlights.filter(
              (h) => h.locator_json.passage_id === p.id,
            );
            return (
              <section
                id={p.id}
                className={`passage passage-${p.type}${d.type === "pdf" ? " pdf-passage" : ""}`}
                key={p.id}
              >
                {p.page != null && (
                  <p className="reader-section-label">Page {p.page}</p>
                )}
                <Tag data-passage={p.id}>
                  {renderHighlights(
                    p.text,
                    marked,
                    selectedMatch?.passageId === p.id
                      ? selectedMatch
                      : undefined,
                  )}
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
      <nav
        className="note-checkpoints"
        aria-label="Reading position and note checkpoints"
      >
        <input
          aria-label="Reading position"
          type="range"
          min="0"
          max={Math.max(0, (d.passages?.length ?? 1) - 1)}
          value={activeIndex}
          disabled={!d.passages?.length}
          onChange={(e) =>
            navigatePassage(d.passages![Number(e.target.value)].id)
          }
        />
        <span>
          Passage {d.passages?.length ? activeIndex + 1 : 0}/
          {d.passages?.length ?? 0}
        </span>
        {cloudPassage && (
          <button
            onClick={() => {
              const element = window.document.getElementById(cloudPassage.id);
              if (!element) return;
              const fraction = Math.min(
                1,
                Math.max(0, cloudPosition?.fraction ?? 0),
              );
              setActivePassage(cloudPassage.id);
              currentPosition.current = {
                passage_id: cloudPassage.id,
                fraction,
              };
              setSelection(null);
              window.getSelection()?.removeAllRanges();
              element.scrollIntoView({ block: "start" });
              if (fraction > 0) scrollPassageOffset(element, fraction);
            }}
          >
            Go to cloud position
          </button>
        )}
        <div className="checkpoint-buttons">
          {d.passages
            ?.filter((p) =>
              notes.some(
                (n) =>
                  n.metadata_json?.source_reference?.locator_json
                    ?.passage_id === p.id,
              ),
            )
            .map((p) => (
              <button
                key={p.id}
                aria-current={p.id === activePassage ? "location" : undefined}
                aria-label={`Notes at passage ${(d.passages?.indexOf(p) ?? 0) + 1}`}
                onClick={() => navigatePassage(p.id)}
              >
                ● {(d.passages?.indexOf(p) ?? 0) + 1}
              </button>
            ))}
        </div>
      </nav>
      <button
        className="note-fab"
        aria-label={
          currentNotes.length
            ? `Notes here (${currentNotes.length}) or add note`
            : "Add note here"
        }
        aria-expanded={panelOpen}
        onClick={openNotes}
        disabled={!d.passages?.some((p) => p.text)}
      >
        ✎{currentNotes.length > 0 && <small>{currentNotes.length}</small>}
      </button>
      {panelOpen && (
        <aside
          className="context note-drawer"
          role="dialog"
          aria-label="Source notes editor"
          onKeyDown={(e) => {
            if (e.key === "Escape") {
              setPanelOpen(false);
              window.document
                .querySelector<HTMLButtonElement>(".note-fab")
                ?.focus();
            }
          }}
        >
          <button
            onClick={() => {
              setPanelOpen(false);
              window.document
                .querySelector<HTMLButtonElement>(".note-fab")
                ?.focus();
            }}
          >
            Close editor
          </button>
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
              <h3>{d.title} — notes</h3>
              <p>
                All notes stay in this source notebook, including notes copied
                to other documents.
              </p>
              {currentNotes.length > 0 && (
                <div aria-label="Notes at current position">
                  {currentNotes.map((n) => (
                    <button
                      key={n.id}
                      disabled={busy}
                      onClick={() => editNote(n)}
                    >
                      Edit note: {noteSummary(n.body)}
                    </button>
                  ))}
                </div>
              )}
              {editorError && <p role="alert">{editorError}</p>}
              <button disabled={busy} onClick={newNote}>
                New note here
              </button>
              {editing?.metadata_json?.source_reference || anchor ? (
                <ReferenceLink
                  reference={
                    editing?.metadata_json?.source_reference ?? {
                      title: d.title,
                      original_url: d.original_url,
                      quoted_text: anchor!.text,
                      locator_json: {
                        passage_id: anchor!.passage_id,
                        start: anchor!.start,
                        end: anchor!.end,
                      },
                    }
                  }
                  onOpenSource={() => {
                    const id =
                      editing?.metadata_json?.source_reference?.locator_json
                        ?.passage_id ?? anchor?.passage_id;
                    setPanelOpen(false);
                    if (id) navigatePassage(id);
                  }}
                />
              ) : (
                <p>Select a passage to write a note.</p>
              )}
              <form
                onSubmit={(e) => {
                  e.preventDefault();
                  void action(async () => {
                    await saveSourceNote();
                  });
                }}
              >
                <NoteEditor
                  key={editing ? `note:${editing.id}` : anchorKey(anchor)}
                  label="Source note"
                  autoFocus
                  disabled={busy}
                  value={note}
                  onChange={setNote}
                  placeholder="What stands out to you?"
                  required
                />
                <button
                  className="primary"
                  disabled={busy || !note.trim() || (!editing && !anchor)}
                >
                  Save note
                </button>
              </form>
              <AddToDraft
                note={editing}
                drafts={drafts}
                disabled={busy || !note.trim() || (!editing && !anchor)}
                ensureSaved={saveSourceNote}
                append={async (draft, sourceNote) => {
                  await api(`notes/${draft.id}/entries`, "POST", {
                    version: draft.version,
                    note_id: sourceNote.id,
                  });
                  await onRefresh();
                }}
              />
              {editing && (
                <button
                  type="button"
                  disabled={busy}
                  onClick={() => void deleteSourceNote(editing)}
                >
                  Delete note
                </button>
              )}
              <h4>All source notes</h4>
              {notes.map((n) => (
                <div className="context-note" key={n.id}>
                  <NoteBody body={n.body} />
                  <button disabled={busy} onClick={() => editNote(n)}>
                    Edit note
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      const id =
                        n.metadata_json?.source_reference?.locator_json
                          ?.passage_id;
                      setPanelOpen(false);
                      if (id) navigatePassage(id);
                    }}
                  >
                    Go to passage
                  </button>
                  <button
                    disabled={busy}
                    onClick={() => void deleteSourceNote(n)}
                  >
                    Delete note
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
      )}
    </div>
  );
}

function ExternalSourceForm({
  onClose,
  onCreated,
}: {
  onClose: () => void;
  onCreated: (source: Document) => void;
}) {
  const [title, setTitle] = useState("");
  const [author, setAuthor] = useState("");
  const [citation, setCitation] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  return (
    <div className="modal-backdrop">
      <form
        className="modal external-source-form"
        role="dialog"
        aria-modal="true"
        aria-label="Add a source without a file"
        onKeyDown={(e) => {
          if (e.key === "Escape" && !saving) onClose();
        }}
        onSubmit={async (e) => {
          e.preventDefault();
          if (saving || !title.trim()) return;
          setSaving(true);
          setError("");
          try {
            const source = await api<Document>("documents/external", "POST", {
              title: title.trim(),
              author,
              citation,
            });
            onCreated(source);
          } catch (e) {
            setError((e as Error).message);
          } finally {
            setSaving(false);
          }
        }}
      >
        <span className="eyebrow">A notebook for every source</span>
        <h2>Add a source without a file</h2>
        <p className="subtle">
          Keep notes on a paper book or any work outside the app. Bring those
          ideas into your writing alongside your other sources.
        </p>
        <label>
          Source title
          <input
            autoFocus
            required
            maxLength={255}
            value={title}
            disabled={saving}
            onChange={(e) => setTitle(e.target.value)}
          />
        </label>
        <label>
          Author (optional)
          <input
            maxLength={255}
            value={author}
            disabled={saving}
            onChange={(e) => setAuthor(e.target.value)}
          />
        </label>
        <label>
          Edition or bibliographic details (optional)
          <textarea
            rows={3}
            maxLength={2000}
            value={citation}
            disabled={saving}
            onChange={(e) => setCitation(e.target.value)}
          />
        </label>
        {error && (
          <p className="error" role="alert">
            {error}
          </p>
        )}
        <div className="note-actions">
          <button type="button" disabled={saving} onClick={onClose}>
            Cancel
          </button>
          <button className="primary" disabled={saving || !title.trim()}>
            {saving ? "Saving…" : "Create notebook"}
          </button>
        </div>
      </form>
    </div>
  );
}

function ExternalNotebook({
  source,
  notes,
  drafts,
  onBack,
  onRefresh,
  setLeaveGuard,
}: {
  source: Document;
  notes: Note[];
  drafts: Note[];
  onBack: () => void;
  onRefresh: () => Promise<void>;
  setLeaveGuard: (guard: (() => boolean) | null) => void;
}) {
  const [edit, setEdit] = useState<Note | null>(null);
  const savedRef = useRef<Note | null>(null);
  const [body, setBody] = useState("");
  const [location, setLocation] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [status, setStatus] = useState("");
  const [reset, setReset] = useState(0);
  const dirty =
    body !== (edit?.body ?? "") ||
    location !== (edit?.metadata_json?.source_reference?.location ?? "");
  useEffect(() => {
    const guard = () =>
      !busy && (!dirty || window.confirm("Discard unsaved note changes?"));
    setLeaveGuard(guard);
    const unload = (e: BeforeUnloadEvent) => {
      if (dirty) {
        e.preventDefault();
        e.returnValue = "";
      }
    };
    window.addEventListener("beforeunload", unload);
    return () => {
      setLeaveGuard(null);
      window.removeEventListener("beforeunload", unload);
    };
  }, [dirty, busy, setLeaveGuard]);
  function begin(note: Note | null) {
    if (busy || (dirty && !window.confirm("Discard unsaved note changes?")))
      return;
    savedRef.current = note;
    setEdit(note);
    setBody(note?.body ?? "");
    setLocation(note?.metadata_json?.source_reference?.location ?? "");
    setError("");
    setStatus("");
    setReset((n) => n + 1);
  }
  async function persist(): Promise<Note> {
    if (!body.trim()) throw new Error("A note needs text.");
    const current = savedRef.current;
    const saved = await api<Note>(
      current ? `notes/${current.id}` : "notes",
      current ? "PATCH" : "POST",
      {
        body,
        external_location: location,
        ...(current
          ? { version: current.version }
          : { document_id: source.id }),
      },
    );
    savedRef.current = saved;
    setEdit(saved);
    setBody(saved.body);
    setLocation(saved.metadata_json?.source_reference?.location ?? "");
    setStatus("Saved");
    await onRefresh();
    return saved;
  }
  async function remove(note: Note) {
    if (busy || !confirmNoteDeletion(note)) return;
    setBusy(true);
    setError("");
    try {
      await api(`notes/${note.id}`, "DELETE");
      if (edit?.id === note.id) {
        savedRef.current = null;
        setEdit(null);
        setBody("");
        setLocation("");
        setStatus("");
      }
      await onRefresh();
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  }
  return (
    <div className="page external-notebook">
      <button className="text-button" onClick={onBack}>
        ← Back to library
      </button>
      <header className="source-bibliography">
        <span className="eyebrow">Source without a file</span>
        <h1>{source.title}</h1>
        {source.author && <p>{source.author}</p>}
        {source.metadata_json?.citation && (
          <p className="subtle">{source.metadata_json.citation}</p>
        )}
        <div className="note-actions">
          <span className="subtle">
            {notes.length} {notes.length === 1 ? "note" : "notes"}
          </span>
          <button
            disabled={busy}
            onClick={async () => {
              if (
                !window.confirm(
                  "Delete this source and all its notes? Writing documents keep their historical copies. This cannot be undone.",
                )
              )
                return;
              setBusy(true);
              setError("");
              try {
                await api(`documents/${source.id}`, "DELETE");
                await onRefresh();
                setLeaveGuard(null);
                onBack();
              } catch (e) {
                setError((e as Error).message);
              } finally {
                setBusy(false);
              }
            }}
          >
            Delete source and notes
          </button>
        </div>
      </header>
      <div className="notebook-layout">
        <section aria-label="Source notes" className="notebook-notes">
          <div className="section-heading">
            <h2>Notes</h2>
            <button disabled={busy} onClick={() => begin(null)}>
              ＋ New note
            </button>
          </div>
          {!notes.length && (
            <div className="notebook-empty">
              <h3>Start with an idea</h3>
              <p>
                Write a thought, a question or a connection. Add a page or
                chapter to find it again, then bring the note into a document.
              </p>
            </div>
          )}
          {notes.map((note) => (
            <article
              className={`note-card ${edit?.id === note.id ? "is-editing" : ""}`}
              key={note.id}
            >
              {note.metadata_json?.source_reference?.location && (
                <p className="note-location">
                  {note.metadata_json.source_reference.location}
                </p>
              )}
              <NoteBody body={note.body} />
              <div className="note-actions">
                <button disabled={busy} onClick={() => begin(note)}>
                  Edit note
                </button>
                <button disabled={busy} onClick={() => void remove(note)}>
                  Delete note
                </button>
              </div>
            </article>
          ))}
        </section>
        <section className="notebook-composer" aria-label="Note composer">
          <div className="section-heading">
            <h2>{edit ? "Editing note" : "New note"}</h2>
            <span className="subtle" role="status">
              {dirty ? "Unsaved changes" : status}
            </span>
          </div>
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              if (busy) return;
              setBusy(true);
              setError("");
              try {
                await persist();
              } catch (e) {
                setError((e as Error).message);
              } finally {
                setBusy(false);
              }
            }}
          >
            <label>
              Page or chapter (optional)
              <input
                value={location}
                maxLength={255}
                disabled={busy}
                placeholder="e.g. pp. 24–26, chapter 3"
                onChange={(e) => {
                  setLocation(e.target.value);
                  setStatus("");
                }}
              />
            </label>
            <NoteEditor
              key={reset}
              label="Note text"
              rows={12}
              value={body}
              onChange={(value) => {
                setBody(value);
                setStatus("");
              }}
              disabled={busy}
            />
            <div className="note-actions">
              <button className="primary" disabled={busy || !body.trim()}>
                {busy ? "Saving…" : edit ? "Update note" : "Save note"}
              </button>
              <small className="subtle">
                Saved notes stay in this source notebook.
              </small>
            </div>
          </form>
          {error && (
            <p className="error" role="alert">
              {error}
            </p>
          )}
          <details className="notebook-attach">
            <summary>Add to a writing document</summary>
            <p className="subtle">
              Your note is saved before it is added. Combine ideas from any of
              your sources.
            </p>
            <AddToDraft
              note={edit}
              drafts={drafts}
              disabled={busy || !body.trim()}
              ensureSaved={async () => {
                setBusy(true);
                setError("");
                try {
                  return await persist();
                } finally {
                  setBusy(false);
                }
              }}
              append={async (draft, note) => {
                await api(`notes/${draft.id}/entries`, "POST", {
                  version: draft.version,
                  note_id: note.id,
                });
                await onRefresh();
              }}
            />
          </details>
        </section>
      </div>
    </div>
  );
}
