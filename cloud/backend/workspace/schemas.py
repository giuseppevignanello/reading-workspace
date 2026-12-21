from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator


class Input(BaseModel):
    model_config = ConfigDict(extra="ignore", strict=True)


class Register(Input):
    name: str = Field(min_length=1, max_length=100)
    email: str = Field(min_length=3, max_length=255, pattern=r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
    password: str = Field(min_length=12, max_length=1024)
    password_confirmation: str
    client: Literal["web", "mobile"] = "web"

    @model_validator(mode="after")
    def valid_password(self):
        if (
            self.password != self.password_confirmation
            or not any(c.isalpha() for c in self.password)
            or not any(c.isdigit() for c in self.password)
        ):
            raise ValueError("Passwords must match and contain letters and numbers.")
        return self


class Login(Input):
    email: str = Field(max_length=255)
    password: str = Field(max_length=1024)
    client: Literal["web", "mobile"] = "web"


class Locator(Input):
    passage_id: str = Field(min_length=1, max_length=100)
    start: int = Field(ge=0)
    end: int = Field(gt=0)

    @model_validator(mode="after")
    def bounds(self):
        if self.end <= self.start:
            raise ValueError("End must follow start.")
        return self


class Capture(Input):
    url: str = Field(min_length=1, max_length=4096)
    title: str | None = Field(default=None, max_length=255)
    collection_ids: list[int] = Field(default_factory=list, max_length=30)
    tags: list[str] = Field(default_factory=list, max_length=30)


class ExternalSource(Input):
    title: str = Field(min_length=1, max_length=255)
    author: str = Field(default="", max_length=255)
    citation: str = Field(default="", max_length=2000)

    @model_validator(mode="after")
    def nonblank_title(self):
        if not self.title.strip():
            raise ValueError("A source needs a title.")
        return self


class DocumentUpdate(Input):
    version: int = Field(ge=0)
    title: str | None = Field(default=None, min_length=1, max_length=255)
    reading_status: Literal["unread", "reading", "completed"] | None = None
    archived: bool | None = None
    collection_ids: list[int] | None = Field(default=None, max_length=30)
    tags: list[str] | None = Field(default=None, max_length=30)


class NoteCreate(Input):
    external_location: str | None = Field(default=None, max_length=255)
    title: str | None = Field(default=None, max_length=255)
    body: str | None = Field(default=None, max_length=100000)
    kind: Literal["draft"] | None = None
    document_id: int | None = None
    highlight_id: int | None = None
    selected_text: str | None = Field(default=None, min_length=1, max_length=20000)
    locator_json: Locator | None = None


class HighlightCreate(Input):
    selected_text: str = Field(min_length=1, max_length=20000)
    locator_json: Locator
    color: Literal["yellow", "green", "blue", "pink"] = "yellow"
    note_text: str | None = Field(default=None, max_length=100000)


class Group(Input):
    name: str = Field(min_length=1, max_length=100)
    description: str | None = Field(default=None, max_length=2000)


class Progress(Input):
    version: int = Field(ge=0)
    progress_value: float = Field(ge=0, le=1)
    position_data_json: dict


class ManifestEntry(Input):
    entity: Literal["documents", "notes", "highlights", "reading_progress", "collections", "tags"]
    local_id: str
    payload_hash: str = Field(pattern="^[a-f0-9]{64}$")
    file_hash: str | None = Field(default=None, pattern="^[a-f0-9]{64}$")
    file_size: int | None = Field(default=None, ge=0, le=100 * 1024 * 1024)


class Manifest(Input):
    id: str
    workspace_id: str
    manifest: list[ManifestEntry] = Field(max_length=20000)
