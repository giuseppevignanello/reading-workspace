<?php

namespace App\Http\Controllers;

use App\Models\AiConversation;
use App\Models\AiMessage;
use App\Models\Document;
use App\Services\AiMeter;
use App\Services\GroundedAi;
use App\Services\Metrics;
use Illuminate\Http\Request;

class AiController extends Controller
{
    public function ask(Request $r)
    {
        return $this->generate($r, false);
    }

    public function summarize(Request $r)
    {
        return $this->generate($r, true);
    }

    private function generate(Request $r, bool $summary)
    {
        $data = $r->validate(['document_id' => 'required_without:document_ids|integer', 'document_ids' => 'required_without:document_id|array|min:1|max:10', 'document_ids.*' => 'required|integer|distinct', 'question' => ($summary ? 'nullable' : 'required').'|string|max:2000', 'conversation_id' => 'nullable|integer']);
        abort_unless(config('workspace.ai.enabled') && config('workspace.ai.policy_approved') && config('workspace.ai.provider') === 'openai-compatible', 503, 'AI is not configured.');
        abort_unless($r->user()->ai_consent, 403, 'Enable AI processing consent in Settings first.');
        $ids = $data['document_ids'] ?? [$data['document_id']];
        sort($ids);
        $documents = Document::where('user_id', $r->user()->id)->whereIn('id', $ids)->get()->keyBy('id');
        abort_unless($documents->count() === count($ids), 404);
        $passages = [];
        $sources = [];
        foreach ($ids as $id) {
            $document = $documents[$id];
            abort_unless(in_array($document->extraction_status, ['ready', 'partial']) && $document->extracted_text, 422, 'Readable source text is required for every selected source.');
            foreach ($document->passages as $passage) {
                $key = count($ids) === 1 ? $passage['id'] : $document->id.':'.$passage['id'];
                $passages[] = [...$passage, 'id' => $key];
                $sources[$key] = ['document_id' => $document->id, 'passage_id' => $passage['id'], 'content_hash' => $document->content_hash];
            }
        }
        if (count($ids) > 1) {
            $interleaved = [];
            $offset = 0;
            do {
                $found = false;
                foreach ($ids as $id) {
                    $passage = $documents[$id]->passages[$offset] ?? null;
                    if ($passage) {
                        $interleaved[] = [...$passage, 'id' => $id.':'.$passage['id']];
                        $found = true;
                    }
                }$offset++;
            } while ($found);
            $passages = $interleaved;
        }
        if (isset($data['conversation_id'])) {
            $conversation = AiConversation::where('user_id', $r->user()->id)->findOrFail($data['conversation_id']);
            $scope = $conversation->document_ids ?? [$conversation->document_id];
            sort($scope);
            abort_unless($scope === $ids, 422, 'Conversation sources cannot change. Start a new conversation.');
        } else {
            $conversation = AiConversation::create(['user_id' => $r->user()->id, 'document_id' => $ids[0], 'document_ids' => $ids, 'title' => $summary ? 'Source summary' : mb_substr($data['question'], 0, 100)]);
        }
        app(AiMeter::class)->reserve($r->user()->id);
        $answer = app(GroundedAi::class)->answer($passages, $data['question'] ?? 'Summarize these sources.', $summary);
        $citations = array_map(function ($citation) use ($sources) {
            $source = $sources[$citation['source_locator_json']['passage_id']];
            $citation['source_locator_json']['passage_id'] = $source['passage_id'];

            return $citation + ['document_id' => $source['document_id'], 'content_hash' => $source['content_hash']];
        }, $answer['citations']);
        AiMessage::create(['user_id' => $r->user()->id, 'conversation_id' => $conversation->id, 'role' => 'user', 'content' => $data['question'] ?? 'Summarize this source.']);
        $message = AiMessage::create(['user_id' => $r->user()->id, 'conversation_id' => $conversation->id, 'role' => 'assistant', 'content' => $answer['answer'], 'model_identifier' => $answer['model_identifier'], 'citations' => $citations, 'token_usage_json' => $answer['token_usage_json']]);
        app(AiMeter::class)->tokens($r->user()->id, $answer['token_usage_json']['total_tokens']);
        Metrics::increment($r->user()->id, 'ai_answer_received');

        return ['conversation_id' => $conversation->id, 'message' => $message, 'kind' => $answer['kind'], 'insufficient_evidence' => $answer['insufficient_evidence']];
    }

    public function conversation(Request $r, $id)
    {
        $c = AiConversation::where('user_id', $r->user()->id)->findOrFail($id);

        return ['conversation' => $c, 'messages' => AiMessage::where('user_id', $r->user()->id)->where('conversation_id', $id)->orderBy('id')->get()];
    }
}
