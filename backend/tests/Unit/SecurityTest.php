<?php

namespace Tests\Unit;

use App\Services\ArticleExtractor;
use App\Services\GroundedAi;
use App\Services\SafeUrl;
use Symfony\Component\HttpKernel\Exception\HttpException;
use Tests\TestCase;

class SecurityTest extends TestCase
{
    public function test_url_normalization_preserves_nontracking_query(): void
    {
        $this->assertSame('https://example.com/a?id=1', app(SafeUrl::class)->normalize('https://EXAMPLE.com/a?utm_source=x&id=1#x'));
    }

    public function test_private_reserved_and_mapped_addresses_are_denied(): void
    {
        foreach (['127.0.0.1', '10.0.0.1', '172.16.1.1', '192.168.1.1', '169.254.169.254', '100.64.0.1', '224.0.0.1', '::1', '::ffff:127.0.0.1', 'fe80::1', 'fc00::1', '2001:db8::1'] as $ip) {
            $this->assertFalse(app(SafeUrl::class)->publicIp($ip), $ip);
        }$this->assertTrue(app(SafeUrl::class)->publicIp('8.8.8.8'));
    }

    public function test_unsafe_scheme_is_rejected(): void
    {
        $this->expectException(\InvalidArgumentException::class);
        app(SafeUrl::class)->normalize('file:///etc/passwd');
    }

    public function test_credentials_in_url_are_rejected(): void
    {
        $this->expectException(\InvalidArgumentException::class);
        app(SafeUrl::class)->normalize('https://user:pass@example.com');
    }

    public function test_extraction_returns_text_without_executable_html(): void
    {
        $html = '<html><head><title>Research</title></head><body><article><h1>Research</h1>'.str_repeat('<p>A useful reading passage with sufficient words to be extracted. <a href="javascript:alert(1)">A link</a><script>alert(1)</script></p>', 20).'</article></body></html>';
        $result = app(ArticleExtractor::class)->extract($html, 'https://example.com');
        $this->assertNotEmpty($result['passages']);
        $this->assertStringNotContainsString('<script', $result['extracted_text']);
        foreach ($result['passages'] as $p) {
            $this->assertEmpty($p['links']);
        }
    }

    public function test_fabricated_ai_quote_is_rejected(): void
    {
        $this->expectException(HttpException::class);
        app(GroundedAi::class)->validateCitations([['passage_id' => 'p0', 'quoted_text' => 'invented']], [['id' => 'p0', 'text' => 'Real source']]);
    }

    public function test_ambiguous_ip_literals_are_rejected_before_fetch(): void
    {
        foreach (['http://2130706433/', 'http://0177.0.0.1/', 'http://0x7f000001/', 'http://127.1/'] as $url) {
            try {
                app(SafeUrl::class)->normalize($url);
                $this->fail('Ambiguous address was accepted.');
            } catch (\InvalidArgumentException $exception) {
                $this->assertSame('ambiguous_ip_literal', $exception->getMessage());
            }
        }
    }
}
