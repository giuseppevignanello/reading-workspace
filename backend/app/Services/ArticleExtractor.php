<?php

namespace App\Services;

use Carbon\Carbon;
use fivefilters\Readability\Configuration;
use fivefilters\Readability\Readability;
use GuzzleHttp\Psr7\Uri;
use GuzzleHttp\Psr7\UriResolver;

class ArticleExtractor
{
    public function extract(string $html, string $url): array
    {
        $reader = new Readability(new Configuration(['OriginalURL' => $url, 'FixRelativeURLs' => true]));
        $reader->parse($html);
        $dom = new \DOMDocument;
        @$dom->loadHTML('<?xml encoding="utf-8" ?>'.($reader->getContent() ?? ''), LIBXML_NONET | LIBXML_NOERROR | LIBXML_NOWARNING);
        $xpath = new \DOMXPath($dom);
        $passages = [];
        foreach ($xpath->query('//h1|//h2|//h3|//h4|//p|//li|//blockquote') as $node) {
            if ($node->parentNode && in_array($node->parentNode->nodeName, ['li', 'blockquote'])) {
                continue;
            }
            $text = trim(preg_replace('/\s+/u', ' ', $node->textContent));
            if (! $text) {
                continue;
            }
            $links = [];
            foreach ($xpath->query('.//a[@href]', $node) as $link) {
                $href = $link->getAttribute('href');
                if (preg_match('~^https?://~i', $href)) {
                    $links[] = ['text' => $link->textContent, 'url' => $href];
                }
            }
            $passages[] = ['id' => 'p'.count($passages), 'type' => $node->nodeName, 'text' => $text, 'links' => $links];
        }
        if (! $passages) {
            throw new \InvalidArgumentException('no_readable_content');
        }
        $text = implode("\n\n", array_column($passages, 'text'));
        $original = new \DOMDocument;
        @$original->loadHTML($html, LIBXML_NONET | LIBXML_NOERROR | LIBXML_NOWARNING);
        $metadata = new \DOMXPath($original);
        $extra = [];
        $lang = $original->documentElement?->getAttribute('lang');
        if ($lang && preg_match('/^[a-z]{2,3}(-[a-z0-9]{2,8})*$/i', $lang)) {
            $extra['language'] = $lang;
        }
        $canonical = $metadata->query('//link[contains(concat(" ",normalize-space(@rel)," ")," canonical ")]/@href')->item(0)?->nodeValue;
        if ($canonical) {
            try {
                $target = (string) UriResolver::resolve(new Uri($url), new Uri($canonical));
                $target = app(SafeUrl::class)->normalize($target);
                if (parse_url($target, PHP_URL_HOST) === parse_url($url, PHP_URL_HOST)) {
                    $extra['canonical_url'] = $target;
                }
            } catch (\Throwable $e) {
            }
        }
        $published = $metadata->query('//meta[@property="article:published_time" or @name="date" or @itemprop="datePublished"]/@content')->item(0)?->nodeValue;
        if ($published && strlen($published) < 50 && preg_match('/^\d{4}-\d{2}-\d{2}/', $published)) {
            try {
                $extra['published_at'] = Carbon::parse($published)->utc();
            } catch (\Throwable $e) {
            }
        }

        return $extra + ['title' => mb_substr($reader->getTitle() ?: parse_url($url, PHP_URL_HOST), 0, 255), 'author' => mb_substr($reader->getAuthor() ?? '', 0, 255) ?: null, 'publisher' => mb_substr($reader->getSiteName() ?? parse_url($url, PHP_URL_HOST), 0, 255) ?: null, 'passages' => $passages, 'extracted_text' => $text, 'content_hash' => hash('sha256', $text), 'extraction_status' => mb_strlen($text) > 300 ? 'ready' : 'partial'];
    }
}
