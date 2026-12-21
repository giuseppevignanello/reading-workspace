export type Passage = {
  id: string;
  type: string;
  text: string;
  page?: number;
  links?: { text: string; url: string }[];
};
export type Document = {
  open_passage_id?: string;
  /** Ephemeral navigation state; never submitted to the API. */
  open_search_query?: string;
  open_search_locator?: SourceReference["locator_json"];
  id: number;
  title: string;
  type: string;
  original_url?: string;
  has_file?: boolean;
  metadata_json?: { citation?: string; source_uuid?: string };
  publisher?: string;
  author?: string;
  extraction_status?: string;
  extraction_error_code?: string;
  reading_status: string;
  archived: boolean;
  version: number;
  passages?: Passage[];
  content_hash?: string;
  tags?: Group[];
  collections?: Group[];
  captured_at: string;
};
export type Group = { id: number; name: string; description?: string };
export type SourceReference = {
  kind?: "external";
  source_uuid?: string;
  author?: string;
  citation?: string;
  location?: string;
  note_key?: string;
  legacy_embedded?: boolean;
  historical_only?: boolean;
  title: string;
  original_url?: string;
  content_hash?: string;
  locator_json?: {
    passage_id: string;
    start: number;
    end: number;
    content_hash?: string;
  };
  quoted_text?: string;
  note_body?: string;
};
export type Note = {
  id: number;
  title?: string;
  body: string;
  document_id?: number;
  metadata_json?: {
    kind?: "draft";
    note_key?: string;
    legacy_body?: string;
    source_reference?: SourceReference;
    references?: SourceReference[];
  };
  version: number;
};
export type Highlight = {
  id: number;
  document_id: number;
  selected_text: string;
  note_text?: string;
  locator_json: {
    passage_id: string;
    start: number;
    end: number;
    content_hash: string;
  };
  color: string;
  version: number;
};
export type Entitlement = {
  active: boolean;
  provider?: string;
  checkout_available?: boolean;
  ends_at: string | null;
  kind: string | null;
  cancel_at_period_end: boolean;
  retention_ends_at: string | null;
  manage_url: string | null;
};
export type User = {
  entitlement: Entitlement;
  id: number;
  name: string;
  email: string;
  ai_consent: boolean;
};
export type Progress = {
  version: number;
  progress_value: number;
  position_data_json?: {
    passage_id?: string;
    page?: number;
    fraction?: number;
  };
};
export type Citation = {
  document_id: number;
  source_locator_json: { passage_id: string };
  quoted_text: string;
  content_hash: string;
};
export type Answer = {
  kind: string;
  message: { content: string; citations: Citation[] };
  insufficient_evidence: boolean;
  conversation_id: number;
};
