<?php

namespace App\Services;

use App\Models\Note;

class SharedNotes
{
    public static function matches(array $reference, Note $note): bool
    {
        $source = $note->metadata_json['source_reference'] ?? null;
        if (! $source || $note->body !== ($reference['note_body'] ?? null)) {
            return false;
        }
        foreach (['title', 'original_url', 'content_hash', 'quoted_text'] as $field) {
            if (($source[$field] ?? null) != ($reference[$field] ?? null)) {
                return false;
            }
        }

        foreach (['passage_id', 'start', 'end'] as $field) {
            if (($source['locator_json'][$field] ?? null) != ($reference['locator_json'][$field] ?? null)) {
                return false;
            }
        }

        return true;
    }

    public static function adoptLegacy(Note $note): void
    {
        $candidates = Note::where('user_id', $note->user_id)->whereNotNull('document_id')->get();
        foreach (Note::where('user_id', $note->user_id)->where('metadata_json->kind', 'draft')->lockForUpdate()->get() as $draft) {
            $metadata = $draft->metadata_json;
            $changed = false;
            foreach ($metadata['references'] ?? [] as $index => $reference) {
                if (isset($reference['note_key']) || ($reference['historical_only'] ?? false) || ! self::matches($reference, $note)) {
                    continue;
                }
                if ($candidates->filter(fn ($candidate) => self::matches($reference, $candidate))->count() !== 1) {
                    $metadata['references'][$index]['historical_only'] = true;
                    $changed = true;

                    continue;
                }
                $metadata['references'][$index]['note_key'] = $note->metadata_json['note_key'];
                $metadata['references'][$index]['legacy_embedded'] = true;
                $changed = true;
            }
            if ($changed) {
                $draft->update(['metadata_json' => $metadata, 'version' => $draft->version + 1]);
            }
        }
    }
}
