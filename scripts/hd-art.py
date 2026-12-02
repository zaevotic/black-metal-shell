#!/usr/bin/env python3
"""
Black Metal Shell — HD Media Artwork Resolver
Upgrades blurry Chromium/Brave 96x96 MPRIS temp thumbnails and low-res
YouTube / YouTube Music URLs to crisp 1280x720 (or 600x600) cached local art.
Uses Python 3 stdlib only.
"""

import hashlib
import json
import os
import re
import struct
import sys
import urllib.parse
import urllib.request

CACHE_DIR = "/tmp/black-metal-hd-art"
UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
BROWSERS = ("brave", "chromium", "chrome", "vivaldi", "edge", "opera", "firefox", "zen", "librewolf")


def jpeg_dims(data: bytes):
    if len(data) < 4 or data[0:2] != b"\xff\xd8":
        return None
    i = 2
    n = len(data)
    while i + 9 < n:
        if data[i] != 0xFF:
            i += 1
            continue
        while i < n and data[i] == 0xFF:
            i += 1
        if i >= n:
            break
        marker = data[i]
        i += 1
        if marker in (0xD8, 0xD9, 0x01) or (0xD0 <= marker <= 0xD7):
            continue
        if i + 2 > n:
            break
        seg_len = struct.unpack(">H", data[i:i + 2])[0]
        if seg_len < 2 or i + seg_len > n:
            break
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            if i + 7 <= n:
                h, w = struct.unpack(">HH", data[i + 3:i + 7])
                return (w, h)
        i += seg_len
    return None


def image_dims_from_bytes(data: bytes):
    if len(data) < 24:
        return None
    # PNG
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", data[16:24])
        return (w, h)
    # JPEG
    if data[:2] == b"\xff\xd8":
        return jpeg_dims(data)
    # WebP
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        chunk = data[12:16]
        if chunk == b"VP8X" and len(data) >= 30:
            w = 1 + int.from_bytes(data[24:27], "little")
            h = 1 + int.from_bytes(data[27:30], "little")
            return (w, h)
        if chunk == b"VP8 " and len(data) >= 30:
            w = struct.unpack("<H", data[26:28])[0] & 0x3FFF
            h = struct.unpack("<H", data[28:30])[0] & 0x3FFF
            return (w, h)
        if chunk == b"VP8L" and len(data) >= 25:
            bits = struct.unpack("<I", data[21:25])[0]
            w = (bits & 0x3FFF) + 1
            h = ((bits >> 14) & 0x3FFF) + 1
            return (w, h)
    return None


def local_file_dims(file_url: str):
    path = urllib.parse.unquote(file_url[7:]) if file_url.startswith("file://") else file_url
    try:
        with open(path, "rb") as f:
            return image_dims_from_bytes(f.read(65536))
    except Exception:
        return None


def http_get(url: str, timeout: float = 4.5):
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": UA,
            "Accept-Language": "en-US,en;q=0.9",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if resp.status != 200:
                return None
            return resp.read()
    except Exception:
        return None


def save_atomic(path: str, data: bytes):
    os.makedirs(CACHE_DIR, exist_ok=True)
    tmp = f"{path}.{os.getpid()}.tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)
    # Lightweight cache pruning if > 120 items
    try:
        entries = [os.path.join(CACHE_DIR, name) for name in os.listdir(CACHE_DIR) if name.endswith(".jpg")]
        if len(entries) > 120:
            entries.sort(key=lambda p: os.path.getmtime(p))
            for old in entries[:-80]:
                try:
                    os.remove(old)
                except OSError:
                    pass
    except OSError:
        pass


def fetch_yt_thumb(vid: str, cache_path: str):
    candidates = (
        f"https://i.ytimg.com/vi/{vid}/maxresdefault.jpg",
        f"https://i.ytimg.com/vi/{vid}/hq720.jpg",
        f"https://i.ytimg.com/vi/{vid}/sddefault.jpg",
        f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg",
    )
    for url in candidates:
        data = http_get(url, timeout=3.5)
        if not data or len(data) < 5000:
            continue
        dims = image_dims_from_bytes(data)
        if dims and dims[0] >= 400:
            save_atomic(cache_path, data)
            return f"file://{cache_path}"
    return None


def extract_yt_id(text: str):
    if not text:
        return None
    patterns = (
        r"i\.ytimg\.com/vi(?:_webp)?/([A-Za-z0-9_-]{11})/",
        r"(?:youtube\.com/watch\?.*?[&?]v=|youtu\.be/|youtube\.com/shorts/|music\.youtube\.com/watch\?.*?[&?]v=)([A-Za-z0-9_-]{11})",
        r"youtube\.com/watch\?v=([A-Za-z0-9_-]{11})",
    )
    for pat in patterns:
        m = re.search(pat, text)
        if m:
            return m.group(1)
    return None


def tokens(s: str):
    return set(re.findall(r"[a-z0-9]+", (s or "").lower()))


def find_video_renderers(obj, out):
    if isinstance(obj, dict):
        if "videoRenderer" in obj and isinstance(obj["videoRenderer"], dict):
            out.append(obj["videoRenderer"])
            return
        for v in obj.values():
            find_video_renderers(v, out)
    elif isinstance(obj, list):
        for item in obj:
            find_video_renderers(item, out)


def search_yt_video_id(title: str, artist: str):
    q = f"{title} {artist}".strip()
    if not q:
        return None
    url = "https://www.youtube.com/results?search_query=" + urllib.parse.quote_plus(q)
    raw = http_get(url, timeout=5.0)
    if not raw:
        return None
    html = raw.decode("utf-8", errors="ignore")

    want_title = tokens(title)
    want_artist = tokens(artist)

    # Prefer structured ytInitialData scoring so we match the exact video
    m = re.search(r"var\s+ytInitialData\s*=\s*(\{.*?\});</script>", html)
    if not m:
        m = re.search(r"ytInitialData\"\s*\]\s*=\s*(\{.*?\});</script>", html)
    if m:
        try:
            data = json.loads(m.group(1))
            renderers = []
            find_video_renderers(data, renderers)
            best_vid = None
            best_score = -1.0
            for idx, r in enumerate(renderers[:12]):
                vid = r.get("videoId")
                if not vid or len(vid) != 11:
                    continue
                runs = r.get("title", {}).get("runs", [])
                r_title = "".join(x.get("text", "") for x in runs)
                o_runs = r.get("ownerText", {}).get("runs", []) or r.get("longBylineText", {}).get("runs", [])
                r_owner = "".join(x.get("text", "") for x in o_runs)

                rt = tokens(r_title)
                ro = tokens(r_owner)
                t_overlap = (len(want_title & rt) / max(1, len(want_title))) if want_title else 0.0
                a_overlap = (len(want_artist & (ro | rt)) / max(1, len(want_artist))) if want_artist else 0.0
                # Tiny rank bias so ties favor YouTube's top result
                score = t_overlap * 3.0 + a_overlap * 1.5 - idx * 0.03
                if score > best_score:
                    best_score = score
                    best_vid = vid
            if best_vid and best_score >= 0.4:
                return best_vid
        except Exception:
            pass

    # Regex fallback: first videoId in search results
    m2 = re.search(r'"videoId"\s*:\s*"([A-Za-z0-9_-]{11})"', html)
    return m2.group(1) if m2 else None


def main():
    title = sys.argv[1] if len(sys.argv) > 1 else ""
    artist = sys.argv[2] if len(sys.argv) > 2 else ""
    raw_url = sys.argv[3] if len(sys.argv) > 3 else ""
    identity = sys.argv[4] if len(sys.argv) > 4 else ""
    track_url = sys.argv[5] if len(sys.argv) > 5 else ""

    if not title and not raw_url:
        return

    key_src = f"{title}|{artist}|{track_url}|{raw_url if raw_url.startswith('http') else ''}"
    key = hashlib.sha1(key_src.encode("utf-8", errors="ignore")).hexdigest()
    cache_path = os.path.join(CACHE_DIR, f"{key}.jpg")

    if os.path.isfile(cache_path) and os.path.getsize(cache_path) > 4000:
        print(f"file://{cache_path}")
        return

    # 1. Exact YouTube video ID from track_url or raw_url
    vid = extract_yt_id(track_url) or extract_yt_id(raw_url)
    if vid:
        res = fetch_yt_thumb(vid, cache_path)
        if res:
            print(res)
            return

    # 2. Googleusercontent / YouTube Music square artwork upscaling
    if "googleusercontent.com" in raw_url or "yt3.ggpht.com" in raw_url:
        up = re.sub(r"=w\d+-h\d+", "=w600-h600", raw_url)
        up = re.sub(r"=s\d+", "=s600", up)
        data = http_get(up, timeout=4.0)
        if data and len(data) > 4000:
            save_atomic(cache_path, data)
            print(f"file://{cache_path}")
            return

    # 3. Chromium / Brave 96x96 local temp-file / data-URI workaround
    ident_l = identity.lower()
    is_browser = any(b in ident_l for b in BROWSERS)
    if is_browser and title:
        if raw_url.startswith("file://"):
            dims = local_file_dims(raw_url)
            if dims and min(dims[0], dims[1]) >= 300:
                # Already high-res local artwork; keep it
                return
        if not raw_url or raw_url.startswith("file://") or raw_url.startswith("data:"):
            found = search_yt_video_id(title, artist)
            if found:
                res = fetch_yt_thumb(found, cache_path)
                if res:
                    print(res)
                    return


if __name__ == "__main__":
    main()
