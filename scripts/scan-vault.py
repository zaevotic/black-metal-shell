#!/usr/bin/env python3
"""
Black Metal Shell — Obsidian / Notes Vault Scanner
Auto-discovers the active Obsidian vault (or accepts a path arg) and outputs
JSON with note count, most recently modified notes, vault name, and folder
clusters for the interactive Memory Vault constellation widget.
"""

import json
import os
import sys
import time


def find_vault_dir(override: str) -> str:
    if override and os.path.isdir(override):
        return override

    obs_json = os.path.expanduser("~/.config/obsidian/obsidian.json")
    if os.path.isfile(obs_json):
        try:
            with open(obs_json, "r", encoding="utf-8") as f:
                data = json.load(f)
            vaults = data.get("vaults", {})
            best_path = ""
            best_ts = -1
            for v in vaults.values():
                p = v.get("path", "")
                ts = v.get("ts", 0)
                if p and os.path.isdir(p) and (v.get("open") or ts > best_ts):
                    best_path = p
                    best_ts = ts
                    if v.get("open"):
                        break
            if best_path:
                return best_path
        except Exception:
            pass

    for cand in (
        os.path.expanduser("~/Documents/Obsidian Vault"),
        os.path.expanduser("~/Notes"),
        os.path.expanduser("~/notes"),
        os.path.expanduser("~/vault"),
    ):
        if os.path.isdir(cand):
            return cand
    return ""


def format_age(mtime: float) -> str:
    diff = max(0, int(time.time() - mtime))
    if diff < 60:
        return "just now"
    if diff < 3600:
        return f"{diff // 60}m ago"
    if diff < 86400:
        return f"{diff // 3600}h ago"
    return f"{diff // 86400}d ago"


def main():
    override = sys.argv[1] if len(sys.argv) > 1 else ""
    vault_dir = find_vault_dir(override)

    if not vault_dir:
        print(json.dumps({
            "found": False,
            "name": "Vault",
            "path": "",
            "noteCount": 0,
            "latestTitle": "no vault found",
            "latestAge": "--",
            "clusters": ["projects", "daily", "courses", "ideas"],
            "recentNotes": [],
        }))
        return

    note_count = 0
    folder_counts = {}
    notes = []

    for root, dirs, files in os.walk(vault_dir):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        rel = os.path.relpath(root, vault_dir)
        top_folder = "root" if rel == "." else rel.split(os.sep)[0]

        for fn in files:
            if not fn.lower().endswith(".md"):
                continue
            note_count += 1
            if top_folder != "root":
                folder_counts[top_folder] = folder_counts.get(top_folder, 0) + 1
            full = os.path.join(root, fn)
            rel_file = os.path.relpath(full, vault_dir)
            try:
                mt = os.path.getmtime(full)
            except OSError:
                mt = 0.0
            notes.append({
                "title": os.path.splitext(fn)[0],
                "rel": os.path.splitext(rel_file)[0],
                "folder": top_folder,
                "mtime": mt,
                "age": format_age(mt) if mt > 0 else "--",
            })

    notes.sort(key=lambda x: x["mtime"], reverse=True)
    recent_notes = [
        {"title": n["title"], "rel": n["rel"], "folder": n["folder"], "age": n["age"]}
        for n in notes[:8]
    ]

    sorted_folders = [
        k for k, _ in sorted(folder_counts.items(), key=lambda kv: kv[1], reverse=True)
    ][:4]
    if not sorted_folders:
        sorted_folders = ["projects", "daily", "courses", "ideas"]

    latest = notes[0] if notes else None
    print(json.dumps({
        "found": True,
        "name": os.path.basename(vault_dir.rstrip(os.sep)) or "Vault",
        "path": vault_dir,
        "noteCount": note_count,
        "latestTitle": latest["title"] if latest else "empty vault",
        "latestAge": latest["age"] if latest else "--",
        "clusters": sorted_folders,
        "recentNotes": recent_notes,
    }))


if __name__ == "__main__":
    main()
