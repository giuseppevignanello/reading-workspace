<?php

namespace App\Jobs;

use App\Models\Document;
use App\Models\User;
use App\Services\ArticleExtractor;
use App\Services\EpubExtractor;
use App\Services\Metrics;
use App\Services\SafeUrl;
use App\Services\SubscriptionAccess;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Smalot\PdfParser\Parser;

class ExtractDocument implements ShouldQueue
{
    use Queueable;

    public int $tries = 3;

    public int $timeout = 60;

    public function __construct(public int $documentId, public int $userId) {}

    private function tenant(\Closure $fn)
    {
        return DB::transaction(function () use ($fn) {
            if (DB::getDriverName() === 'pgsql') {
                DB::select("select set_config('app.user_id', ?, true)", [(string) $this->userId]);
            }

            return $fn();
        });
    }

    public function handle(SafeUrl $urls, ArticleExtractor $extractor): void
    {
        if (! app(SubscriptionAccess::class)->active(User::findOrFail($this->userId))) {
            return;
        }
        $document = $this->tenant(function () {
            $d = Document::where('user_id', $this->userId)->lockForUpdate()->find($this->documentId);
            if (! $d || ! in_array($d->extraction_status, ['queued', 'processing'])) {
                return null;
            }
            $d->update(['extraction_status' => 'processing', 'extraction_error_code' => null, 'version' => $d->version + 1]);

            return $d;
        });
        if (! $document) {
            return;
        }
        try {
            if ($document->type === 'web_article') {
                $page = $urls->fetch($document->original_url);
                $data = $extractor->extract($page['body'], $page['url']);
            } else {
                $bytes = Crypt::decryptString(Storage::disk(config('workspace.storage_disk'))->get($document->file_storage_key));
                if ($document->type === 'epub') {
                    $data = app(EpubExtractor::class)->extract($bytes);
                    $passages = $data['passages'];
                } elseif ($document->type === 'pdf') {
                    $pdf = (new Parser)->parseContent($bytes);
                    $passages = [];
                    foreach ($pdf->getPages() as $i => $page) {
                        $passages[] = ['id' => 'page'.($i + 1), 'type' => 'p', 'page' => $i + 1, 'text' => $page->getText()];
                    }
                } else {
                    $parts = preg_split('/\n\s*\n/u', $bytes);
                    $passages = [];
                    foreach ($parts as $i => $text) {
                        $passages[] = ['id' => 'p'.$i, 'type' => 'p', 'text' => $text];
                    }
                }
                $text = implode("\n\n", array_column($passages, 'text'));
                $data = ($data ?? []) + ['passages' => $passages, 'extracted_text' => $text, 'content_hash' => hash('sha256', $text), 'extraction_status' => trim($text) ? 'ready' : 'partial'];
            }
            $this->tenant(function () use ($data) {
                $d = Document::where('user_id', $this->userId)->lockForUpdate()->find($this->documentId);
                if (! $d) {
                    return;
                }$d->update($data + ['extraction_error_code' => null, 'extraction_completed_at' => now(), 'version' => $d->version + 1]);
                Metrics::increment($this->userId, 'article_extraction_succeeded');
            });
        } catch (\Throwable $e) {
            $this->markFailed($e instanceof \InvalidArgumentException ? $e->getMessage() : 'extraction_failed');
        }
    }

    private function markFailed(string $code): void
    {
        $this->tenant(function () use ($code) {
            $d = Document::where('user_id', $this->userId)->find($this->documentId);
            if (! $d) {
                return;
            }$d->update(['extraction_status' => $code === 'unsupported_content' ? 'unsupported' : 'failed', 'extraction_error_code' => $code, 'version' => $d->version + 1]);
            Metrics::increment($this->userId, 'article_extraction_failed');
        });
    }

    public function failed(?\Throwable $exception): void
    {
        $this->markFailed('processing_interrupted');
    }
}
