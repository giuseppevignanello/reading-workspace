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
        $data = $r->validate(['document_id' => 'required|integer', 'question' => ($summary ? 'nullable' : 'required').'|string|max:2000', 'conversation_id' => 'nullable|integer']);
        abort_unless(config('workspace.ai.enabled') && config('workspace.ai.policy_approved') && config('workspace.ai.provider') === 'openai-compatible', 503, 'AI is not configured.');
        abort_unless($r->user()->ai_consent, 403, 'Enable AI processing consent in Settings first.');
        $d = Document::where('user_id', $r->user()->id)->findOrFail($data['document_id']);
        abort_unless(in_array($d->extraction_status, ['ready', 'partial']) && $d->extracted_text, 422, 'Readable source text is required.');
        app(AiMeter::class)->reserve($r->user()->id);
        $conversation = isset($data['conversation_id']) ? AiConversation::where('user_id', $r->user()->id)->where('document_id', $d->id)->findOrFail($data['conversation_id']) : AiConversation::create(['user_id' => $r->user()->id, 'document_id' => $d->id, 'title' => $summary ? 'Source summary' : mb_substr($data['question'], 0, 100)]);
        $answer = app(GroundedAi::class)->answer($d->passages, $data['question'] ?? 'Summarize this source.', $summary);
        $citations = array_map(fn ($c) => $c + ['document_id' => $d->id, 'content_hash' => $d->content_hash], $answer['citations']);
        AiMessage::create(['user_id' => $r->user()->id, 'conversation_id' => $conversation->id, 'role' => 'user', 'content' => $data['question'] ?? 'Summarize this source.']);
        $message = AiMessage::create(['user_id' => $r->user()->id, 'conversation_id' => $conversation->id, 'role' => 'assistant', 'content' => $answer['answer'], 'model_identifier' => $answer['model_identifier'], 'citations' => $citations, 'token_usage_json' => $answer['token_usage_json']]);
        app(AiMeter::class)->tokens($r->user()->id, $answer['token_usage_json']['total_tokens']);
        Metrics::increment($r->user()->id, 'ai_answer_received');

        return ['conversation_id' => $conversation->id, 'message' => $message, 'kind' => $answer['kind'], 'insufficient_evidence' => $answer['insufficient_evidence']];
    }

    public function conversation(Request $r, $id)
    {
        $c = AiConversation::where('user_id', $r->user()->id)->findOrFail($id);

        return ['conversation' => $c, 'messages' => AiMessage::where('user_id', $r->user()->id)->where('conversation_id',$id)->orderBy('id')->get()];
    }
}
