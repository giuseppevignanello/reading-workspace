import hashlib
import http.client
import io
import ipaddress
import re
import socket
import ssl
import time
import zipfile
from urllib.parse import parse_qsl, urlencode, urljoin, urlsplit, urlunsplit
from xml.etree import ElementTree

from bs4 import BeautifulSoup
from pypdf import PdfReader

from .security import fail


def public_ip(value):
    try:
        ip = ipaddress.ip_address(value)
        if not ip.is_global or ip.is_multicast:
            return False
        if ip.version == 6:
            return ip in ipaddress.ip_network("2000::/3") and not any(
                ip in ipaddress.ip_network(net) for net in ("2001::/23", "2002::/16", "3fff::/20")
            )
        return True
    except ValueError:
        return False


def normalize_url(value):
    try:
        parts = urlsplit(value.strip())
        host = (parts.hostname or "").lower().rstrip(".")
        if (
            parts.scheme not in {"http", "https"}
            or not host
            or parts.username is not None
            or parts.password is not None
            or parts.port not in {None, 80, 443}
            or "%" in host
            or re.search(r"[^a-z0-9.\-:]", host)
            or any(ord(c) < 33 for c in value)
        ):
            raise ValueError()
        try:
            ipaddress.ip_address(host)
        except ValueError:
            if re.fullmatch(r"(?:0x[0-9a-f]+|[0-9]+)(?:\.(?:0x[0-9a-f]+|[0-9]+)){0,3}", host):
                raise ValueError()
        else:
            if not public_ip(host):
                raise ValueError()
        netloc = ("[" + host + "]") if ":" in host else host
        if parts.port:
            netloc += ":" + str(parts.port)
        query = [
            (k, v)
            for k, v in parse_qsl(parts.query, keep_blank_values=True)
            if not re.match(r"^(utm_|fbclid$|gclid$|mc_cid$|mc_eid$)", k, re.IGNORECASE)
        ]
        return urlunsplit((parts.scheme, netloc, parts.path or "/", urlencode(query), ""))
    except (ValueError, AttributeError):
        fail(422, "invalid_url")


class PinnedHTTPS(http.client.HTTPSConnection):
    def __init__(self, host, ip, port, timeout):
        super().__init__(host, port, timeout=timeout, context=ssl.create_default_context())
        self.pinned_ip = ip

    def connect(self):
        raw = socket.create_connection((self.pinned_ip, self.port), self.timeout)
        self.sock = self._context.wrap_socket(raw, server_hostname=self.host)


def safe_fetch(url):
    deadline = time.monotonic() + 25
    for _ in range(5):
        url = normalize_url(url)
        parts = urlsplit(url)
        port = parts.port or (443 if parts.scheme == "https" else 80)
        ips = list(
            dict.fromkeys(
                result[4][0]
                for result in socket.getaddrinfo(parts.hostname, port, type=socket.SOCK_STREAM)
            )
        )
        if not ips or any(not public_ip(ip) for ip in ips):
            raise ValueError("blocked_address")
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise ValueError("fetch_timeout")
        connection = (
            PinnedHTTPS(parts.hostname, ips[0], port, min(remaining, 10))
            if parts.scheme == "https"
            else http.client.HTTPConnection(ips[0], port, timeout=min(remaining, 10))
        )
        try:
            connection.request(
                "GET",
                urlunsplit(("", "", parts.path or "/", parts.query, "")),
                headers={
                    "Host": parts.netloc,
                    "User-Agent": "ReadingWorkspace/1.0",
                    "Accept": "text/html",
                    "Accept-Encoding": "identity",
                },
            )
            response = connection.getresponse()
            if response.status in {301, 302, 303, 307, 308}:
                location = response.getheader("Location")
                if not location:
                    raise ValueError("invalid_redirect")
                url = urljoin(url, location)
                continue
            if response.status != 200 or "text/html" not in response.getheader("Content-Type", ""):
                raise ValueError("unsupported_response")
            if response.getheader("Content-Encoding", "identity") != "identity":
                raise ValueError("unsupported_encoding")
            content = bytearray()
            while True:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise ValueError("fetch_timeout")
                if connection.sock:
                    connection.sock.settimeout(min(remaining, 10))
                chunk = response.read(32768)
                if not chunk:
                    break
                content.extend(chunk)
                if len(content) > 2 * 1024 * 1024:
                    raise ValueError("response_too_large")
            return bytes(content), url
        finally:
            connection.close()
    raise ValueError("redirect_limit")


def html_passages(content):
    soup = BeautifulSoup(content, "html.parser")
    for node in soup(["script", "style", "iframe", "object", "form", "nav", "footer"]):
        node.decompose()
    root = soup.find("article") or soup.find("main") or soup.body or soup
    passages = []
    for node in root.find_all(["p", "h1", "h2", "h3", "h4", "li", "blockquote"]):
        if node.find_parent(["li", "blockquote"]):
            continue
        text = " ".join(node.get_text(" ", strip=True).split())
        if not text:
            continue
        links = [
            {"text": link.get_text(" ", strip=True), "url": link["href"]}
            for link in node.find_all("a", href=True)
            if urlsplit(link["href"]).scheme in {"https", "http"}
        ]
        passages.append(
            {"id": "p" + str(len(passages)), "type": node.name, "text": text, "links": links}
        )
    if not passages:
        text = root.get_text(" ", strip=True)
        if text:
            passages = [{"id": "p0", "type": "p", "text": text}]
    return passages, soup


def extracted(passages, **extra):
    text = "\n\n".join(p["text"] for p in passages)
    if not text.strip():
        raise ValueError("no_readable_content")
    if len(text) > 2000000 or len(passages) > 10000:
        raise ValueError("extracted_content_too_large")
    return {
        **extra,
        "passages": passages,
        "extracted_text": text,
        "content_hash": hashlib.sha256(text.encode()).hexdigest(),
        "extraction_status": "ready" if len(text) > 300 else "partial",
        "extraction_error_code": None,
    }


def extract_article(url):
    content, final_url = safe_fetch(url)
    passages, soup = html_passages(content)
    title = soup.title.get_text(" ", strip=True) if soup.title else urlsplit(final_url).hostname
    return extracted(passages, title=title[:255], publisher=urlsplit(final_url).hostname)


def extract_file(content, kind):
    if kind == "text":
        text = content.decode("utf-8-sig")
        return extracted(
            [
                {"id": "p" + str(i), "type": "p", "text": part}
                for i, part in enumerate(re.split(r"\n\s*\n", text))
                if part.strip()
            ]
        )
    if kind == "pdf":
        reader = PdfReader(io.BytesIO(content))
        if len(reader.pages) > 2000:
            raise ValueError("pdf_page_limit")
        return extracted(
            [
                {
                    "id": f"page{i + 1}",
                    "type": "p",
                    "page": i + 1,
                    "text": page.extract_text() or "",
                }
                for i, page in enumerate(reader.pages)
            ]
        )
    if kind == "epub":
        with zipfile.ZipFile(io.BytesIO(content)) as archive:
            entries = archive.infolist()
            if (
                len(entries) > 2000
                or sum(e.file_size for e in entries) > 100 * 1024 * 1024
                or any(e.file_size > 2 * 1024 * 1024 or e.flag_bits & 1 for e in entries)
            ):
                raise ValueError("epub_bounds")

            def xml(name):
                raw = archive.read(name)
                if b"<!DOCTYPE" in raw.upper() or b"<!ENTITY" in raw.upper():
                    raise ValueError("unsafe_xml")
                return ElementTree.fromstring(raw)

            if "META-INF/encryption.xml" in archive.namelist():
                raise ValueError("encrypted_epub")
            container = xml("META-INF/container.xml")
            path = container.find(".//{*}rootfile").attrib["full-path"]
            package = xml(path)
            manifest = {
                item.attrib["id"]: item.attrib["href"]
                for item in package.findall(".//{*}manifest/{*}item")
            }
            spine = package.findall(".//{*}spine/{*}itemref")
            if len(spine) > 1000:
                raise ValueError("epub_chapter_limit")
            passages = []
            for chapter in spine:
                target = urljoin(path, manifest[chapter.attrib["idref"]])
                if target.startswith("/") or ".." in target.split("/") or urlsplit(target).scheme:
                    raise ValueError("invalid_epub_path")
                parts, _ = html_passages(archive.read(target))
                for part in parts:
                    part["id"] = "p" + str(len(passages))
                    passages.append(part)
            return extracted(passages)
    raise ValueError("unsupported_format")
