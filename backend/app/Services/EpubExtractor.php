<?php

namespace App\Services;

class EpubExtractor
{
    public function extract(string $bytes): array
    {
        $path = tempnam(sys_get_temp_dir(), 'reading-epub-');
        $zip = new \ZipArchive;
        try {
            file_put_contents($path, $bytes);
            if ($zip->open($path) !== true) {
                throw new \InvalidArgumentException('invalid_epub');
            }
            if ($zip->numFiles > 2000) {
                throw new \InvalidArgumentException('epub_limits');
            }$expanded = 0;
            for ($i = 0; $i < $zip->numFiles; $i++) {
                $stat = $zip->statIndex($i);
                $expanded += $stat['size'];
                if ($expanded > 104857600 || $stat['size'] > 2097152) {
                    throw new \InvalidArgumentException('epub_limits');
                }
            }
            if ($zip->locateName('META-INF/encryption.xml') !== false) {
                throw new \InvalidArgumentException('encrypted_epub_unsupported');
            }
            $read = function (string $name) use ($zip): string {
                $value = $zip->getFromName($name);
                if ($value === false) {
                    throw new \InvalidArgumentException('missing_epub_entry');
                }

                return $value;
            };
            $xml = function (string $source): \DOMXPath {
                if (stripos($source, '<!DOCTYPE') !== false || stripos($source, '<!ENTITY') !== false) {
                    throw new \InvalidArgumentException('invalid_epub_xml');
                }$dom = new \DOMDocument;
                if (! @$dom->loadXML($source, LIBXML_NONET)) {
                    throw new \InvalidArgumentException('invalid_epub_xml');
                }

                return new \DOMXPath($dom);
            };
            $container = $xml($read('META-INF/container.xml'));
            $root = $container->query('//*[local-name()="rootfile"]/@full-path')->item(0)?->nodeValue;
            if (! $root) {
                throw new \InvalidArgumentException('missing_epub_package');
            }
            $package = $xml($read($root));
            $manifest = [];
            foreach ($package->query('//*[local-name()="manifest"]/*[local-name()="item"]') as $item) {
                $manifest[$item->getAttribute('id')] = $item->getAttribute('href');
            }
            $passages = [];
            $chapter = 0;
            foreach ($package->query('//*[local-name()="spine"]/*[local-name()="itemref"]') as $item) {
                $href = $manifest[$item->getAttribute('idref')] ?? null;
                if (! $href || ++$chapter > 1000) {
                    throw new \InvalidArgumentException('invalid_epub_spine');
                }
                $parts = [];
                foreach (explode('/', dirname($root).'/'.rawurldecode(explode('#', $href)[0])) as $part) {
                    if ($part === '.' || $part === '') {
                        continue;
                    }if ($part === '..') {
                        if (! $parts) {
                            throw new \InvalidArgumentException('invalid_epub_path');
                        }array_pop($parts);
                    } else {
                        $parts[] = $part;
                    }
                }
                $dom = new \DOMDocument;
                @$dom->loadHTML('<?xml encoding="UTF-8"?>'.$read(implode('/', $parts)), LIBXML_NONET | LIBXML_NOERROR | LIBXML_NOWARNING);
                $xpath = new \DOMXPath($dom);
                foreach ($xpath->query('//script|//style|//iframe|//object|//embed|//form|//nav') as $node) {
                    $node->parentNode->removeChild($node);
                }
                foreach ($xpath->query('//h1|//h2|//h3|//h4|//p|//li|//blockquote') as $node) {
                    if (in_array($node->parentNode?->nodeName, ['li', 'blockquote'])) {
                        continue;
                    }$text = trim(preg_replace('/\s+/u', ' ', $node->textContent));
                    if ($text !== '') {
                        $passages[] = ['id' => 'chapter'.($chapter - 1).'p'.count($passages), 'type' => $node->nodeName, 'text' => $text];
                    }
                }
            }
            if (! $passages) {
                throw new \InvalidArgumentException('no_readable_content');
            }$text = implode("\n\n", array_column($passages, 'text'));
            if (strlen($text) > 2097152) {
                throw new \InvalidArgumentException('epub_limits');
            }

            return ['title' => mb_substr($package->query('//*[local-name()="title"]')->item(0)?->textContent ?? 'EPUB', 0, 255), 'passages' => $passages, 'extracted_text' => $text, 'content_hash' => hash('sha256', $text), 'extraction_status' => 'ready'];
        } finally {
            if ($zip->status === \ZipArchive::ER_OK && $zip->numFiles > 0) {
                $zip->close();
            }if (is_file($path)) {
                unlink($path);
            }
        }
    }
}
