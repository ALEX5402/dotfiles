#!/usr/bin/env python3
"""Upload files to BuzzHeavier (via the w.bzzhr.co proxy) into the `alex` directory.

Examples:
    # upload one file into ~/alex on BuzzHeavier (created under root if missing)
    ./buzzuploader.py ~/Downloads/sample.mp4

    # upload several files, with a custom note
    ./buzzuploader.py --note "my backup" a.zip b.tar.zst

    # EXAMPLE: generate a big file and upload it (deleted afterwards unless --keep)
    ./buzzuploader.py --big-file 50MB
    ./buzzuploader.py --big-file 100MB --keep-big-file

    # anonymous upload (no account dir, expires after a few days)
    ./buzzuploader.py --anon file.txt

Notes:
  * Proxy fallback chain (tried in order, sticky once one works):
    API     https://bzzhr.co        -> https://bzzhr.to        -> https://buzzheavier.com
    Upload  https://w.bzzhr.co      -> https://w.bzzhr.to      -> https://w.buzzheavier.com
    Override with comma-separated --api-base / --upload-base (or $BUZZ_API_BASE /
    $BUZZ_UPLOAD_BASE). Note: as of 2026-12-20 w.bzzhr.to does not resolve yet
    and w.buzzheavier.com times out from some networks; both are still tried
    automatically if the primary fails.
  * DNS is always forced through public resolvers (1.1.1.1 -> 8.8.8.8 ->
    9.9.9.9; --dns-servers to override, 'system' to opt out) for every
    lookup, API and upload alike. Set BUZZ_DNS_DEBUG=1 to log answers.
  * Token: $BUZZHEAVIER_TOKEN, else parsed from ~/.config/fish/secrets.fish.
    Never hard-code the token in this file.
  * Progress bar goes to stderr; the resulting link/JSON goes to stdout.
"""
from __future__ import annotations

import argparse
import base64
import http.client
import json
import os
import re
import socket
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime
from pathlib import Path

# Proxy fallback chains, tried in order (sticky: last working host goes first).
API_BASES = ["https://bzzhr.co", "https://bzzhr.to", "https://buzzheavier.com"]
UPLOAD_BASES = ["https://w.bzzhr.co", "https://w.bzzhr.to", "https://w.buzzheavier.com"]
_ACTIVE_API_BASE: str | None = None
_ACTIVE_UPLOAD_BASE: str | None = None
USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) buzzuploader/1.0"
CHUNK = 1024 * 1024  # 1 MiB


def _parse_bases(value: str | None, default: list[str]) -> list[str]:
    """'https://a, https://b' -> ['https://a', 'https://b'] (deduped, order kept)."""
    if not value:
        return list(default)
    out: list[str] = []
    for part in value.split(","):
        part = part.strip().rstrip("/")
        if part and part not in out:
            out.append(part)
    return out or list(default)


def _ordered_bases(bases: list[str], active: str | None) -> list[str]:
    """Start at the last working host, then wrap around in declared order."""
    if active and active in bases:
        i = bases.index(active)
        return bases[i:] + bases[:i]
    return list(bases)


# ---------------------------------------------------------------- forced DNS
# Always resolve through public resolvers, never the system resolver (which
# intermittently returns dead origin IPs / hanging IPv6 for these hosts):
#   1.1.1.1 -> 8.8.8.8 -> 9.9.9.9
# Implemented as a tiny stdlib UDP DNS client + a socket.getaddrinfo override,
# so urllib/http.client connections (API and uploads) all use it.
DNS_SERVERS = ["1.1.1.1", "8.8.8.8", "9.9.9.9"]
_DNS_CACHE: dict[str, tuple[float, list[str]]] = {}
_DNS_NEGATIVE: dict[str, float] = {}
_ORIG_GETADDRINFO = socket.getaddrinfo
_DNS_INSTALLED = False


def _is_ip(s) -> bool:
    if not isinstance(s, str):
        return False
    for fam in (socket.AF_INET, socket.AF_INET6):
        try:
            socket.inet_pton(fam, s)
            return True
        except OSError:
            continue
    return False


def _dns_query(server: str, host: str, qtype: int, timeout: float = 3.0) -> tuple[int, list[str], int]:
    """One UDP DNS query. Returns (rcode, [ips], min_ttl)."""
    tid = struct.unpack(">H", os.urandom(2))[0]
    qname = b"".join(bytes([len(p)]) + p.encode() for p in host.rstrip(".").split(".")) + b"\x00"
    pkt = struct.pack(">HHHHHH", tid, 0x0100, 1, 0, 0, 0) + qname + struct.pack(">HH", qtype, 1)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.settimeout(timeout)
        s.sendto(pkt, (server, 53))
        data, _ = s.recvfrom(4096)
    if len(data) < 12:
        raise OSError("short DNS response")
    rtid, flags, qd, an, _, _ = struct.unpack(">HHHHHH", data[:12])
    if rtid != tid or not flags & 0x8000:
        raise OSError("bad DNS response header")
    rcode = flags & 0xF
    off = 12

    def skip_name(o: int) -> int:
        while o < len(data):
            l = data[o]
            if l == 0:
                return o + 1
            if l & 0xC0 == 0xC0:
                return o + 2
            o += l + 1
        return o

    for _ in range(qd):
        off = skip_name(off) + 4
    ips: list[str] = []
    min_ttl = 0
    for _ in range(an):
        off = skip_name(off)
        if off + 10 > len(data):
            break
        typ, _cls, ttl, rdlen = struct.unpack(">HHIH", data[off:off + 10])
        off += 10
        rdata = data[off:off + rdlen]
        off += rdlen
        if rcode == 0 and ttl and (min_ttl == 0 or ttl < min_ttl):
            min_ttl = ttl
        if typ == 1 and rdlen == 4:
            ips.append(socket.inet_ntoa(rdata))
        elif typ == 28 and rdlen == 16:
            ips.append(socket.inet_ntop(socket.AF_INET6, rdata))
    return rcode, ips, min_ttl


def _resolve_forced(host: str) -> list[str]:
    """Resolve via DNS_SERVERS in order (A+AAAA from the first that answers)."""
    key = host.rstrip(".").lower()
    now = time.monotonic()
    hit = _DNS_CACHE.get(key)
    if hit and hit[0] > now:
        return list(hit[1])
    if _DNS_NEGATIVE.get(key, 0) > now:
        raise socket.gaierror(-2, f"{host}: NXDOMAIN (forced DNS, cached)")
    errors: list[str] = []
    for server in DNS_SERVERS:
        try:
            ips: list[str] = []
            ttl = 0
            nxdomain = False
            for qtype in (1, 28):  # A, AAAA
                rcode, ans, t = _dns_query(server, key, qtype)
                if rcode == 3:
                    nxdomain = True
                    break
                if rcode != 0:
                    raise OSError(f"rcode {rcode}")
                ips.extend(ans)
                if t and (ttl == 0 or t < ttl):
                    ttl = t
            if nxdomain:  # every public resolver relays the same root: definitive
                _DNS_NEGATIVE[key] = now + 60
                raise socket.gaierror(-2, f"{host}: NXDOMAIN (via {server}, forced DNS)")
            if not ips:
                errors.append(f"{server}: no A/AAAA")
                continue
            seen: set[str] = set()
            uniq = [ip for ip in ips if not (ip in seen or seen.add(ip))]
            v6 = [ip for ip in uniq if ":" in ip]
            v4 = [ip for ip in uniq if ":" not in ip]
            ordered: list[str] = []
            for i in range(max(len(v6), len(v4))):  # interleave families
                if i < len(v6):
                    ordered.append(v6[i])
                if i < len(v4):
                    ordered.append(v4[i])
            _DNS_CACHE[key] = (now + min(max(ttl or 60, 30), 300), ordered)
            if os.environ.get("BUZZ_DNS_DEBUG"):
                print(f"DNS {host} via {server} -> {ordered}", file=sys.stderr)
            return ordered
        except socket.gaierror:
            raise
        except (OSError, struct.error) as e:
            errors.append(f"{server}: {e}")
    raise socket.gaierror(-2, f"{host}: forced DNS failed ({'; '.join(errors)})")


def _forced_getaddrinfo(host, port, family=0, type=0, proto=0, flags=0):
    if host is None or not isinstance(host, str) or _is_ip(host) or host == "localhost":
        return _ORIG_GETADDRINFO(host, port, family, type, proto, flags)
    if isinstance(port, str):
        try:
            port = socket.getservbyname(port)
        except OSError:
            port = 0
    socktype = type if type else socket.SOCK_STREAM
    if not proto:
        proto = socket.IPPROTO_TCP if socktype == socket.SOCK_STREAM else socket.IPPROTO_UDP
    out = []
    for ip in _resolve_forced(host):
        fam = socket.AF_INET6 if ":" in ip else socket.AF_INET
        if family not in (0, socket.AF_UNSPEC) and fam != family:
            continue
        sockaddr = (ip, port, 0, 0) if fam == socket.AF_INET6 else (ip, port)
        out.append((fam, socktype, proto, "", sockaddr))
    if not out:
        raise socket.gaierror(-2, f"{host}: no address of requested family via forced DNS")
    return out


def install_forced_dns(servers: list[str] | None = None) -> None:
    global DNS_SERVERS, _DNS_INSTALLED
    if servers is not None:
        DNS_SERVERS = list(servers)
    if not _DNS_INSTALLED:
        socket.getaddrinfo = _forced_getaddrinfo
        _DNS_INSTALLED = True


# ---------------------------------------------------------------- token / api
def token_candidates(cli_token: REDACTED | None) -> list[str]:
    out: list[str] = []
    if cli_token:
        REDACTED
    env = os.environ.get("BUZZHEAVIER_TOKEN", "").strip()
    if env:
        out.append(env)
    secrets = REDACTED"~/.config/fish/secrets.fish").expanduser()
    if secrets.is_file():
        try:
            text = secrets.read_text(errors="replace")
        except OSError:
            text = ""
        m = re.search(r"BUZZHEAVIER_TOKEN[^'\n]*'([^']+)'", text) or re.search(
            r"BUZZHEAVIER_TOKEN\s+(\S+)", text
        )
        if m and m.group(1) not in out:
            out.append(m.group(1))
    return out


def api_request(token: REDACTED, method: str, path: str, payload: dict | None = None,
                retries: int = 2, bases: list[str] | None = None) -> dict:
    """One API call with proxy failover: bzzhr.co -> bzzhr.to -> buzzheavier.com.

    Network errors / timeouts / 403 / 404 / 429 / 5xx fail over to the next
    host; a 401 (bad token) or other 4xx is definitive and raised at once.
    The first host that works becomes sticky for the rest of the run.
    """
    global _ACTIVE_API_BASE
    ordered = _ordered_bases(bases or API_BASES, _ACTIVE_API_BASE)
    data = json.dumps(payload).encode() if payload is not None else None
    errors: list[str] = []
    for bi, base in enumerate(ordered):
        url = base + path
        for attempt in range(retries):
            req = urllib.request.Request(url, data=data, method=method, headers={
                "Authorization": f"Bearer {token}",
                "User-Agent": USER_AGENT,
                "Accept": "application/json",
                **({"Content-Type": "application/json"} if data else {}),
            })
            try:
                # short timeout: DNS sometimes returns a dead origin IP whose SYN
                # hangs; failing over / retrying re-resolves fast instead
                with urllib.request.urlopen(req, timeout=10) as r:
                    body = r.read().decode()
                if base != _ACTIVE_API_BASE:
                    if _ACTIVE_API_BASE:
                        print(f"API host {_ACTIVE_API_BASE} failed, now using {base}", file=sys.stderr)
                    _ACTIVE_API_BASE = base
                return json.loads(body or "{}")
            except urllib.error.HTTPError as e:
                body = e.read().decode(errors="replace")
                if e.code == 401:
                    raise PermissionError(
                        f"401 Unauthorized from {url} (bad/expired token?): {body}") from e
                if e.code in (403, 404, 429) or e.code >= 500:
                    errors.append(f"{base} HTTP {e.code}")
                    break  # next host, don't hammer a dead one
                raise RuntimeError(f"{method} {url} -> HTTP {e.code}: {body[:500]}") from e
            except (urllib.error.URLError, ConnectionError, TimeoutError, OSError,
                    json.JSONDecodeError) as e:
                errors.append(f"{base}: {e}")
                if attempt < retries - 1:
                    time.sleep(1)
        if bi < len(ordered) - 1:
            print(f"API host {base} failed ({errors[-1] if errors else '?'}), "
                  f"trying {ordered[bi + 1]} ...", file=sys.stderr)
    raise RuntimeError(f"{method} {path} failed on all API hosts: " + "; ".join(errors))


def pick_working_token(candidates: list[str]) -> str:
    """Return the first token that /api/account accepts."""
    errors = []
    for tok in candidates:
        try:
            api_request(tok, "GET", "/api/account", retries=2)
            return tok
        except Exception as e:  # keep trying other candidates
            errors.append(str(e))
    raise SystemExit(
        "No working BuzzHeavier token. Tried $BUZZHEAVIER_TOKEN and "
        "~/.config/fish/secrets.fish.\n  " + "\n  ".join(errors)
        + "\nFix the token, or use --anon for an anonymous upload."
    )


def children_of(node: dict) -> list[dict]:
    for key in ("children", "items", "contents", "files"):
        v = node.get(key)
        if isinstance(v, list):
            return [c for c in v if isinstance(c, dict)]
    return []


def data_of(resp: dict) -> dict:
    d = resp.get("data", resp)
    return d if isinstance(d, dict) else {}


def find_dir(token: REDACTED, root_id: str, name: str, max_depth: int = 4) -> str | None:
    """Breadth-first search under root for a directory called `name`."""
    seen: set[str] = set()
    queue: list[tuple[str, int]] = [(root_id, 0)]
    while queue:
        dir_id, depth = queue.pop(0)
        if dir_id in seen or depth > max_depth:
            continue
        seen.add(dir_id)
        try:
            node = data_of(api_request(token, "GET", f"/api/fs/{urllib.parse.quote(dir_id)}"))
        except Exception:
            continue
        for child in children_of(node):
            if not child.get("isDirectory"):
                continue
            if child.get("name") == name and child.get("id"):
                return str(child["id"])
            if child.get("id"):
                queue.append((str(child["id"]), depth + 1))
    return None


def resolve_alex_dir(token: REDACTED, dir_name: str, create: bool) -> str:
    root = data_of(api_request(token, "GET", "/api/fs"))
    root_id = root.get("id")
    if not root_id:
        raise SystemExit(f"Could not get root directory id from /api/fs: {root}")
    # root response may already list children (e.g. an existing `alex`)
    for child in children_of(root):
        if child.get("isDirectory") and child.get("name") == dir_name and child.get("id"):
            return str(child["id"])
    found = find_dir(token, str(root_id), dir_name)
    if found:
        return found
    if not create:
        raise SystemExit(f"Directory '{dir_name}' not found under root and --no-create-dir given.")
    print(f"Directory '{dir_name}' not found, creating under root {root_id} ...", file=sys.stderr)
    created = data_of(api_request(
        token, "POST", f"/api/fs/{urllib.parse.quote(str(root_id))}", {"name": dir_name}))
    cid = created.get("id")
    if not cid:
        raise SystemExit(f"Create directory succeeded but no id in response: {created}")
    return str(cid)


# ---------------------------------------------------------------- progress bar
def fmt_size(n: float) -> str:
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if n < 1024 or unit == "TiB":
            return f"{n:.1f} {unit}" if unit != "B" else f"{int(n)} B"
        n /= 1024
    return f"{n:.1f} TiB"


class ProgressBar:
    """Simple \r progress bar on stderr: bar, %, bytes, speed, ETA."""

    def __init__(self, total: int, label: str, enabled: bool = True, width: int = 30):
        self.total = max(total, 1)
        self.label = label
        self.enabled = enabled
        self.width = width
        self.done = 0
        self.start = time.monotonic()
        self._last_print = 0.0

    def update(self, n: int, force: bool = False) -> None:
        self.done += n
        if not self.enabled:
            return
        now = time.monotonic()
        if not force and now - self._last_print < 0.08 and self.done < self.total:
            return
        self._last_print = now
        elapsed = max(now - self.start, 1e-9)
        speed = self.done / elapsed
        eta = (self.total - self.done) / speed if speed else 0
        pct = min(100.0, 100 * self.done / self.total)
        filled = int(self.width * self.done / self.total)
        bar = "#" * filled + "-" * (self.width - filled)
        sys.stderr.write(
            f"\r{self.label} |{bar}| {pct:5.1f}% "
            f"{fmt_size(self.done)}/{fmt_size(self.total)} "
            f"{fmt_size(speed)}/s ETA {eta:.0f}s   "
        )
        sys.stderr.flush()

    def finish(self) -> None:
        if self.enabled:
            self.update(0, force=True)
            sys.stderr.write("\n")
            sys.stderr.flush()


class ProgressReader:
    """File-like wrapper so http.client streams the file while reporting progress."""

    def __init__(self, raw, bar: ProgressBar):
        self.raw = raw
        self.bar = bar

    def read(self, size: int = -1) -> bytes:
        data = self.raw.read(CHUNK if size is None or size < 0 else size)
        if data:
            self.bar.update(len(data))
        return data

    def readable(self) -> bool:
        return True


# ---------------------------------------------------------------- upload
def parse_size(s: str) -> int:
    m = re.fullmatch(r"(\d+(?:\.\d+)?)\s*(B|KB|MB|GB|TB|KIB|MIB|GIB|TIB)?", s.strip(), re.I)
    if not m:
        raise argparse.ArgumentTypeError(f"bad size {s!r} (try 50MB, 1GB, 1048576)")
    mult = {"": 1, "B": 1, "KB": 10**3, "MB": 10**6, "GB": 10**9, "TB": 10**12,
            "KIB": 1024, "MIB": 1024**2, "GIB": 1024**3, "TIB": 1024**4}
    return int(float(m.group(1)) * mult[m.group(2).upper() if m.group(2) else ""])


def make_big_file(path: Path, size: int) -> Path:
    print(f"Generating big file {path} ({fmt_size(size)}) ...", file=sys.stderr)
    with open(path, "wb") as f:
        remaining = size
        while remaining > 0:
            block = os.urandom(min(remaining, CHUNK))
            f.write(block)
            remaining -= len(block)
    return path


def _find_existing(token: REDACTED | None, parent_id: str | None, name: str, size: int) -> dict | None:
    """If a previous attempt actually stored this file, return its record.

    Guards against duplicates when a connection drops after the server has
    the whole file but before the response arrives.
    """
    if not token or not parent_id:
        return None
    try:
        node = data_of(api_request(token, "GET", f"/api/fs/{urllib.parse.quote(parent_id)}"))
    except Exception:
        return None
    for child in children_of(node):
        if child.get("name") == name and child.get("size") == size and not child.get("isDirectory"):
            return {"code": 200, "data": child}
    return None


def upload_one(path: Path, *, upload_base: str | list[str], token: REDACTED | None, parent_id: str | None,
               note: str | None, location_id: str | None, retries: int,
               show_progress: bool) -> dict:
    """PUT the file, failing over through the upload proxy chain per round:
    w.bzzhr.co -> w.bzzhr.to -> w.buzzheavier.com (sticky once one works).
    `retries` is the number of full rounds over all hosts.
    """
    global _ACTIVE_UPLOAD_BASE
    if not path.is_file():
        raise SystemExit(f"error: file does not exist: {path}")
    name = path.name
    if len(name) > 500:
        raise SystemExit(f"error: file name longer than 500 chars: {name!r}")
    size = path.stat().st_size
    bases = [upload_base] if isinstance(upload_base, str) else list(upload_base)

    params: dict[str, str] = {}
    if location_id:
        params["locationId"] = location_id
    if note is not None:
        params["note"] = base64.b64encode(note[:500].encode()).decode()
    qs = ("?" + urllib.parse.urlencode(params)) if params else ""
    seg = f"/{urllib.parse.quote(parent_id, safe='')}/" if parent_id else "/"
    url_path = f"{seg}{urllib.parse.quote(name, safe='')}{qs}"

    last_err: Exception | None = None
    first_attempt = True
    for rnd in range(1, retries + 1):
        for base in _ordered_bases(bases, _ACTIVE_UPLOAD_BASE):
            if not first_attempt:
                existing = _find_existing(token, parent_id, name, size)
                if existing is not None:
                    print(f"  {name} already stored on the server "
                          f"(id {data_of(existing).get('id')}), not re-uploading", file=sys.stderr)
                    return existing
            first_attempt = False
            host = urllib.parse.urlparse(base).hostname or base
            label = f"Uploading {name} via {host}" + ("" if rnd == 1 else f" (round {rnd})")
            bar = ProgressBar(size, label, enabled=show_progress)
            conn: http.client.HTTPSConnection | None = None
            try:
                with open(path, "rb") as raw:
                    parsed = urllib.parse.urlparse(base)
                    # short connect timeout so a dead host fails over in 15s,
                    # then a long one for the actual transfer
                    conn = http.client.HTTPSConnection(parsed.hostname, parsed.port or 443, timeout=15)
                    conn.connect()
                    if conn.sock is not None:
                        conn.sock.settimeout(120)
                    conn.blocksize = CHUNK
                    headers = {"Content-Length": str(size), "User-Agent": USER_AGENT}
                    if token:
                        REDACTED"Authorization"] = f"Bearer {token}"
                    conn.request("PUT", url_path, body=ProgressReader(raw, bar), headers=headers)
                    resp = conn.getresponse()
                    body = resp.read().decode(errors="replace")
                bar.finish()
                if resp.status in (200, 201):
                    if base != _ACTIVE_UPLOAD_BASE:
                        if _ACTIVE_UPLOAD_BASE:
                            print(f"Upload host {_ACTIVE_UPLOAD_BASE} failed, now using {base}", file=sys.stderr)
                        _ACTIVE_UPLOAD_BASE = base
                    return json.loads(body)
                if resp.status in (403, 404, 408, 429) or resp.status >= 500:
                    last_err = RuntimeError(f"{base} HTTP {resp.status}: {body[:200]}")
                    print(f"  {base} -> HTTP {resp.status}, trying next host ...", file=sys.stderr)
                else:  # definitive client error (e.g. 400 bad parent/note): same everywhere
                    raise SystemExit(f"Upload failed HTTP {resp.status} for {name} via {base}: {body[:500]}")
            except SystemExit:
                raise
            except (OSError, http.client.HTTPException, json.JSONDecodeError) as e:
                last_err = e
                bar.finish()
                print(f"  {base} failed ({e}), trying next host ...", file=sys.stderr)
            finally:
                if conn is not None:
                    try:
                        conn.close()
                    except Exception:
                        pass
        if rnd < retries:
            print(f"  all upload hosts failed in round {rnd}, retrying in 2s ...", file=sys.stderr)
            time.sleep(2)
    raise SystemExit(f"Upload failed for {name} on all upload hosts ({', '.join(bases)}): {last_err}")


def default_note(path: Path) -> str:
    st = path.stat()
    mtime = datetime.fromtimestamp(st.st_mtime).strftime("%Y-%m-%d %H:%M:%S")
    return f"{path.name} • {st.st_size // 1024} KB • Modified: {mtime}"


# ---------------------------------------------------------------- main
def main(argv: list[str] | None = None) -> int:
    global API_BASES, UPLOAD_BASES
    p = argparse.ArgumentParser(description="Upload files to BuzzHeavier via bzzhr.co (fallback: bzzhr.to, buzzheavier.com) into the 'alex' directory.")
    p.add_argument("files", nargs="*", type=Path, help="file(s) to upload")
    p.add_argument("--big-file", metavar="SIZE", help="EXAMPLE: generate a big file of SIZE (e.g. 50MB) and upload it")
    p.add_argument("--big-file-path", type=Path, help="where to put the generated big file (default ./big-example-<SIZE>.bin)")
    p.add_argument("--keep-big-file", action="store_true", help="keep the generated big file after a successful upload")
    p.add_argument("--dir-name", default=os.environ.get("BUZZ_DIR_NAME", "alex"), help="target directory name (default: alex)")
    p.add_argument("--parent-id", default=os.environ.get("BUZZHEAVIER_PARENT_ID") or os.environ.get("ALEX_DIR_ID"),
                   help="target directory id (skips lookup; overrides --dir-name)")
    p.add_argument("--no-create-dir", action="store_true", help="fail instead of creating --dir-name if missing")
    p.add_argument("--anon", action="store_true", help="anonymous upload to default location (no account dir)")
    p.add_argument("--upload-base", default=os.environ.get("BUZZ_UPLOAD_BASE", ",".join(UPLOAD_BASES)),
                   help="comma-separated upload proxy base(s), tried in order until one works "
                        f"(default: {','.join(UPLOAD_BASES)}; a single value = only that host)")
    p.add_argument("--api-base", default=os.environ.get("BUZZ_API_BASE", ",".join(API_BASES)),
                   help="comma-separated API base(s), tried in order until one works "
                        f"(default: {','.join(API_BASES)}; a single value = only that host)")
    p.add_argument("--location-id", help="storage location id (see GET /api/locations)")
    p.add_argument("--note", help="note shown under the download link (default: auto note like the fish helper)")
    p.add_argument("--no-note", action="store_true", help="send no note")
    p.add_argument("--dns-servers", default=os.environ.get("BUZZ_DNS_SERVERS", ",".join(DNS_SERVERS)),
                   help="DNS resolvers forced for ALL lookups (API + upload), tried in order; "
                        f"'system' disables forcing (default: {','.join(DNS_SERVERS)})")
    p.add_argument("--token", help="BuzzHeavier account token (default: $BUZZHEAVIER_TOKEN / fish secrets.fish)")
    p.add_argument("--retries", type=int, default=2,
                   help="rounds over all hosts before giving up (default: 2)")
    p.add_argument("--no-progress", action="store_true", help="hide the progress bar")
    p.add_argument("--json", action="store_true", help="print the raw JSON response per file")
    p.add_argument("--dry-run", action="store_true", help="resolve the target dir and print the upload URL, then exit")
    args = p.parse_args(argv)
    API_BASES = _parse_bases(args.api_base, API_BASES)
    UPLOAD_BASES = _parse_bases(args.upload_base, UPLOAD_BASES)
    if args.dns_servers.strip().lower() != "system":
        dns_servers = _parse_bases(args.dns_servers, DNS_SERVERS)
        bad = [s for s in dns_servers if not _is_ip(s) or ":" in s]
        if bad:
            p.error(f"--dns-servers must be IPv4 addresses, got {bad}")
        install_forced_dns(dns_servers)
        print(f"Forced DNS: {' -> '.join(dns_servers)} (system resolver bypassed)", file=sys.stderr)

    generated: Path | None = None
    if args.big_file:
        size = parse_size(args.big_file)
        generated = args.big_file_path or Path(f"big-example-{args.big_file}.bin")
        make_big_file(generated, size)
        args.files = [*args.files, generated]
    if not args.files:
        p.error("no files given (pass files, or --big-file 50MB for the example)")

    token: REDACTED | None = None
    parent_id: str | None = None
    if not args.anon:
        token = REDACTED
        parent_id = args.parent_id or resolve_alex_dir(token, args.dir_name, create=not args.no_create_dir)
        print(f"Target directory '{args.dir_name}': {parent_id}", file=sys.stderr)

    if args.dry_run:
        for f in args.files:
            seg = f"/{parent_id}/" if parent_id else "/"
            for base in UPLOAD_BASES:
                print(f"PUT {base}{seg}{urllib.parse.quote(f.name, safe='')}  ({f.stat().st_size if f.is_file() else '?'})")
        print(f"API chain: {' -> '.join(API_BASES)}", file=sys.stderr)
        return 0

    ok = 0
    for f in args.files:
        note = None if (args.no_note or args.anon) else (args.note if args.note is not None else default_note(f))
        result = upload_one(f, upload_base=UPLOAD_BASES, token=REDACTED,
                            parent_id=parent_id, note=note, location_id=args.location_id,
                            retries=args.retries, show_progress=not args.no_progress)
        data = data_of(result)
        fid = data.get("id", "")
        print(f"✅ {f.name} -> https://buzzheavier.com/{fid}")
        if args.json:
            print(json.dumps(result, indent=2))
        ok += 1

    if generated is not None and generated.exists() and not args.keep_big_file:
        generated.unlink()
        print(f"Removed generated big file {generated}", file=sys.stderr)
    print(f"Done: {ok} uploaded", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
