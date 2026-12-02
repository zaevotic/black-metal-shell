#!/usr/bin/env python3
"""
Black Metal Shell — Synced Lyrics Resolver (lrclib.net)
Fetches timestamped LRC lines for the currently playing track and caches JSON
under /tmp/black-metal-lyrics/. Pure Python 3 stdlib.
"""

import hashlib
import json
import os
import re
import sys
import urllib.parse
import urllib.request

CACHE_DIR = "/tmp/black-metal-lyrics"
UA = "black-metal-shell/1.0 (https://github.com/zaevotic/black-metal-shell)"


def clean_title(raw: str) -> str:
    s = raw or ""
    # Remove common YouTube / bracketed noise
    s = re.sub(r"\[[^\]]*\]", " ", s)
    s = re.sub(r"\((?:official|lyrics?|audio|video|hd|4k|mv|visualizer|music video)[^)]*\)", " ", s, flags=re.I)
    s = re.sub(r"\s+", " ", s).strip(" -|")
    return s


def clean_artist(raw: str) -> str:
    s = raw or ""
    s = re.sub(r"\s*-\s*Topic$", "", s, flags=re.I)
    s = re.sub(r"\s*(?:VEVO|Official)$", "", s, flags=re.I)
    return s.strip()


def http_json(url: str, timeout: float = 5.0):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if resp.status != 200:
                return None
            return json.loads(resp.read().decode("utf-8", errors="ignore"))
    except Exception:
        return None


def parse_lrc(lrc_text: str):
    lines = []
    if not lrc_text:
        return lines
    tag_re = re.compile(r"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]")
    for raw_line in lrc_text.splitlines():
        matches = list(tag_re.finditer(raw_line))
        if not matches:
            continue
        text = tag_re.sub("", raw_line).strip()
        if not text:
            text = "· · ·"
        for m in matches:
            mins = int(m.group(1))
            secs = int(m.group(2))
            frac = m.group(3) or "0"
            ms = int(frac.ljust(3, "0")[:3])
            t = mins * 60.0 + secs + ms / 1000.0
            lines.append({"time": round(t, 3), "text": text})
    lines.sort(key=lambda x: x["time"])
    return lines


def query_lrclib(title: str, artist: str, duration: float):
    t = clean_title(title)
    a = clean_artist(artist)
    if not t:
        return None

    # Handle "Artist - Song" YouTube titles when artist is missing/channel name
    alt_artist, alt_title = "", ""
    if " - " in t:
        parts = t.split(" - ", 1)
        alt_artist = parts[0].strip()
        alt_title = parts[1].strip()

    # 1. Exact get if artist & duration look valid
    if a and duration > 10:
        params = urllib.parse.urlencode({
            "track_name": t,
            "artist_name": a,
            "duration": int(round(duration)),
        })
        res = http_json(f"https://lrclib.net/api/get?{params}")
        if isinstance(res, dict) and (res.get("syncedLyrics") or res.get("plainLyrics")):
            return res

    # 2. Search with track + artist
    queries = []
    if a:
        queries.append({"track_name": t, "artist_name": a})
    if alt_title and alt_artist:
        queries.append({"track_name": alt_title, "artist_name": alt_artist})
    queries.append({"q": f"{t} {a}".strip()})

    for qparams in queries:
        qs = urllib.parse.urlencode(qparams)
        arr = http_json(f"https://lrclib.net/api/search?{qs}")
        if not isinstance(arr, list) or not arr:
            continue
        # Prefer entries with syncedLyrics and closest duration
        best = None
        best_score = -1e9
        for item in arr[:8]:
            if not isinstance(item, dict):
                continue
            has_sync = bool(item.get("syncedLyrics"))
            has_plain = bool(item.get("plainLyrics"))
            if not has_sync and not has_plain:
                continue
            score = 100.0 if has_sync else 10.0
            if duration > 10 and item.get("duration"):
                diff = abs(float(item["duration"]) - duration)
                score -= min(60.0, diff * 1.5)
            if score > best_score:
                best_score = score
                best = item
        if best:
            return best
    return None


def main():
    title = sys.argv[1] if len(sys.argv) > 1 else ""
    artist = sys.argv[2] if len(sys.argv) > 2 else ""
    duration = float(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3] else 0.0

    if not title:
        print(json.dumps({"synced": False, "lines": []}))
        return

    os.makedirs(CACHE_DIR, exist_ok=True)
    key = hashlib.sha1(f"{title}|{artist}|{int(round(duration))}".encode("utf-8", errors="ignore")).hexdigest()
    cache_path = os.path.join(CACHE_DIR, f"{key}.json")

    if os.path.isfile(cache_path):
        try:
            with open(cache_path, "r", encoding="utf-8") as f:
                print(f.read().strip())
                return
        except Exception:
            pass

    data = query_lrclib(title, artist, duration)
    out = {"synced": False, "lines": [], "plain": []}
    if data:
        synced = parse_lrc(data.get("syncedLyrics") or "")
        if synced:
            out = {"synced": True, "lines": synced, "plain": []}
        else:
            plain = [ln.strip() for ln in (data.get("plainLyrics") or "").splitlines() if ln.strip()]
            out = {"synced": False, "lines": [], "plain": plain[:40]}

    payload = json.dumps(out)
    try:
        with open(cache_path, "w", encoding="utf-8") as f:
            f.write(payload)
    except Exception:
        pass
    print(payload)


if __name__ == "__main__":
    main()
