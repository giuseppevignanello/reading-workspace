<?php

namespace App\Services;

use GuzzleHttp\Psr7\Uri;
use GuzzleHttp\Psr7\UriResolver;
use InvalidArgumentException;
use Symfony\Component\HttpFoundation\IpUtils;

class SafeUrl
{
    public function normalize(string $url): string
    {
        $p = parse_url(trim($url));
        if (! $p || ! in_array(strtolower($p['scheme'] ?? ''), ['http', 'https']) || empty($p['host']) || isset($p['user']) || isset($p['pass']) || ! in_array($p['port'] ?? null, [null, 80, 443])) {
            throw new InvalidArgumentException('invalid_url');
        }
        $host = strtolower(rtrim($p['host'], '.'));
        if (preg_match('/^(?:0x[0-9a-f]+|[0-9]+)(?:\.(?:0x[0-9a-f]+|[0-9]+)){0,3}$/i', $host) && ! filter_var($host, FILTER_VALIDATE_IP)) {
            throw new InvalidArgumentException('ambiguous_ip_literal');
        }
        if (str_contains($host, '%') || preg_match('/[^a-z0-9.\-\[\]:]/i', $host)) {
            throw new InvalidArgumentException('invalid_host');
        }
        $query = [];
        foreach (explode('&', $p['query'] ?? '') as $part) {
            if (! $part) {
                continue;
            }$key = urldecode(explode('=', $part)[0]);
            if (! preg_match('/^(utm_|fbclid$|gclid$|mc_cid$|mc_eid$)/i', $key)) {
                $query[] = $part;
            }
        }

        return strtolower($p['scheme']).'://'.$host.(isset($p['port']) ? ':'.$p['port'] : '').($p['path'] ?? '/').($query ? '?'.implode('&', $query) : '');
    }

    public function publicIp(string $ip): bool
    {
        $ip = trim($ip, '[]');
        if (! filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE)) {
            return false;
        }
        if (str_contains($ip, ':')) {
            $bytes = inet_pton($ip);

            return $bytes !== false && (ord($bytes[0]) & 0xE0) === 0x20 && ! IpUtils::checkIp($ip, ['2001::/23', '2001:db8::/32', '2002::/16', '3fff::/20']);
        }
        $parts = array_map('intval', explode('.', $ip));

        return $parts[0] > 0 && $parts[0] < 224 && ! ($parts[0] === 100 && $parts[1] >= 64 && $parts[1] <= 127) && ! ($parts[0] === 192 && in_array($parts[1], [0, 2])) && ! ($parts[0] === 198 && in_array($parts[1], [18, 19, 51])) && ! ($parts[0] === 203 && $parts[1] === 0 && $parts[2] === 113);
    }

    public function resolve(string $host): array
    {
        $host = trim($host, '[]');
        if (filter_var($host, FILTER_VALIDATE_IP)) {
            $ips = [$host];
        } else {
            $records = dns_get_record($host, DNS_A | DNS_AAAA);
            $ips = array_values(array_filter(array_map(fn ($r) => $r['ip'] ?? $r['ipv6'] ?? null, $records ?: [])));
        }
        if (! $ips) {
            throw new InvalidArgumentException('dns_failed');
        }
        foreach ($ips as $ip) {
            if (! $this->publicIp($ip)) {
                throw new InvalidArgumentException('blocked_address');
            }
        }

        return $ips;
    }

    public function fetch(string $url): array
    {
        $deadline = microtime(true) + 25;
        for ($redirect = 0; $redirect <= 4; $redirect++) {
            $url = $this->normalize($url);
            $p = parse_url($url);
            $ips = $this->resolve($p['host']);
            $body = '';
            $headers = [];
            $tooLarge = false;
            $remaining = (int) ceil($deadline - microtime(true));
            if ($remaining <= 0) {
                throw new InvalidArgumentException('fetch_timeout');
            }
            $curl = curl_init($url);
            $ip = str_contains($ips[0], ':') ? '['.$ips[0].']' : $ips[0];
            curl_setopt_array($curl, [CURLOPT_FOLLOWLOCATION => false, CURLOPT_PROTOCOLS => CURLPROTO_HTTP | CURLPROTO_HTTPS, CURLOPT_CONNECTTIMEOUT => min(5, $remaining), CURLOPT_TIMEOUT => $remaining, CURLOPT_PROXY => '', CURLOPT_RESOLVE => [$p['host'].':'.($p['port'] ?? ($p['scheme'] === 'https' ? 443 : 80)).':'.$ip], CURLOPT_USERAGENT => 'ReadingWorkspace/1.0 (private article capture)', CURLOPT_SSL_VERIFYPEER => true, CURLOPT_SSL_VERIFYHOST => 2,
                CURLOPT_HEADERFUNCTION => function ($c, $line) use (&$headers) {
                    $pair = explode(':', $line, 2);
                    if (count($pair) === 2) {
                        $headers[strtolower(trim($pair[0]))] = trim($pair[1]);
                    }

                    return strlen($line);
                },
                CURLOPT_WRITEFUNCTION => function ($c, $chunk) use (&$body, &$tooLarge) {
                    if (strlen($body) + strlen($chunk) > 2097152) {
                        $tooLarge = true;

                        return 0;
                    }$body .= $chunk;

                    return strlen($chunk);
                }]);
            $ok = curl_exec($curl);
            $status = curl_getinfo($curl, CURLINFO_RESPONSE_CODE);
            curl_close($curl);
            if ($tooLarge) {
                throw new InvalidArgumentException('response_too_large');
            }if ($ok === false) {
                throw new InvalidArgumentException('fetch_failed');
            }
            if (in_array($status, [301, 302, 303, 307, 308])) {
                if ($redirect === 4 || ! isset($headers['location'])) {
                    throw new InvalidArgumentException('redirect_limit');
                }
                $url = (string) UriResolver::resolve(new Uri($url), new Uri($headers['location']));

                continue;
            }
            if ($status !== 200) {
                throw new InvalidArgumentException(in_array($status, [401, 403]) ? 'access_restricted' : 'http_error');
            }
            $type = strtolower($headers['content-type'] ?? '');
            if (! str_contains($type, 'text/html') && ! str_contains($type, 'application/xhtml+xml')) {
                throw new InvalidArgumentException('unsupported_content');
            }

            return ['url' => $url, 'body' => $body];
        }throw new InvalidArgumentException('redirect_limit');
    }
}
