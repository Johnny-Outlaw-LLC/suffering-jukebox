"""Serve selected music folders to the Roku over the home network."""

import argparse
import hashlib
import ipaddress
import json
import re
import shutil
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from mutagen import File, MutagenError


FORMATS = {".mp3": ("mp3", "audio/mpeg"), ".mp4": ("mp4", "video/mp4")}
COVERS = ("cover.jpg", "folder.jpg", "cover.png", "folder.png")


def number(tag):
    first = tag.partition("/")[0].strip()
    return int(first) if first.isdecimal() and len(first) < 5 else 0


def read_tags(path):
    try:
        media = File(path, easy=True)
        if media is not None:
            return {key: str(values[0]).strip() for key, values in media.items() if values}
    except (OSError, MutagenError, ValueError):
        pass
    return {}


def inside(path, root):
    """Exclude symlinks and junctions that resolve outside the music root."""
    try:
        return path.is_file() and path.resolve().is_relative_to(root)
    except (OSError, RuntimeError):
        return False


def scan(root, artist_names):
    files = {}
    tracks = []

    def register(path, content_type):
        relative = path.relative_to(root).as_posix()
        key = "/media/" + hashlib.sha256(relative.encode()).hexdigest()[:32] + path.suffix.lower()
        files[key] = (path, content_type)
        return key

    for name in artist_names:
        folder = root / name
        resolved_folder = folder.resolve()
        if folder.parent != root or not folder.is_dir() or resolved_folder.parent != root:
            raise ValueError(f"Artist folder must be directly inside the music folder: {name}")
        for path in folder.rglob("*"):
            media_format = FORMATS.get(path.suffix.lower())
            if media_format is None or not inside(path, resolved_folder):
                continue
            try:
                added_at = datetime.fromtimestamp(path.stat().st_mtime, timezone.utc).isoformat()
            except OSError:
                continue

            stream_format, content_type = media_format
            tags = read_tags(path)
            fallback_album = path.relative_to(folder).parts[0] if path.parent != folder else ""
            fallback_title = path.stem.removeprefix(f"{name} - ")
            title = tags.get("title", "")
            cover = next((path.parent / filename for filename in COVERS
                          if inside(path.parent / filename, resolved_folder)), None)
            release_date = tags.get("date", tags.get("year", ""))
            if not re.fullmatch(r"[0-9]{4}(?:-[0-9]{2}(?:-[0-9]{2})?)?", release_date):
                release_date = ""
            tracks.append({
                "title": title if title and "\ufffd" not in title else fallback_title,
                "artist": name,
                "album": tags.get("album") or fallback_album,
                "disc": number(tags.get("discnumber", "")),
                "track": number(tags.get("tracknumber", "")),
                "releaseDate": release_date,
                "addedAt": added_at,
                "format": stream_format,
                "path": register(path, content_type),
                "art": register(cover, "image/png" if cover.suffix == ".png" else "image/jpeg") if cover else "",
            })

    tracks.sort(key=lambda item: (item["artist"].casefold(), item["album"].casefold(),
                                  item["disc"], item["track"], item["title"].casefold(), item["path"]))
    return tracks, files


def byte_range(header, size):
    match = re.fullmatch(r"bytes=(\d{0,20})-(\d{0,20})", header)
    if not match or not size:
        return None
    first, last = match.groups()
    if not first:
        if not last or not int(last):
            return None
        return max(0, size - int(last)), size - 1
    start = int(first)
    end = min(int(last), size - 1) if last else size - 1
    return (start, end) if start <= end else None


class LibraryHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.serve(send_body=True)

    def do_HEAD(self):
        self.serve(send_body=False)

    def serve(self, send_body):
        try:
            self.send_resource(send_body)
        except (BrokenPipeError, ConnectionResetError):
            # The player can close a stream when the user skips or seeks.
            pass

    def send_resource(self, send_body):
        if self.path == "/catalog.json":
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(self.server.catalog)))
            self.end_headers()
            if send_body:
                self.wfile.write(self.server.catalog)
            return

        entry = self.server.files.get(self.path)
        if entry is None or not inside(entry[0], self.server.root):
            self.send_error(404)
            return
        path, content_type = entry
        try:
            file = path.open("rb")
        except OSError:
            self.send_error(404)
            return

        with file:
            file.seek(0, 2)
            size = file.tell()
            requested = self.headers.get("Range")
            if requested is not None:
                limits = byte_range(requested, size)
                if limits is None:
                    self.send_response(416)
                    self.send_header("Content-Range", f"bytes */{size}")
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                start, end = limits
                self.send_response(206)
                self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
            else:
                start, end = 0, size - 1
                self.send_response(200)

            remaining = end - start + 1
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(remaining))
            self.send_header("Accept-Ranges", "bytes")
            self.end_headers()
            if not send_body:
                return
            file.seek(start)
            if requested is None:
                shutil.copyfileobj(file, self.wfile, 64 * 1024)
                return
            while remaining:
                chunk = file.read(min(64 * 1024, remaining))
                if not chunk:
                    break
                self.wfile.write(chunk)
                remaining -= len(chunk)


class LibraryServer(ThreadingHTTPServer):
    def verify_request(self, request, client_address):
        return self.client_network is None or ipaddress.ip_address(client_address[0]) in self.client_network


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path, help="Folder containing the selected artist directories")
    parser.add_argument("--artist", action="append", required=True, help="Artist folder to serve. Repeat for each artist.")
    parser.add_argument("--bind", default="127.0.0.1", help="LAN IPv4 address reachable by the Roku")
    parser.add_argument("--port", type=int, default=8743)
    parser.add_argument("--client-network", type=ipaddress.IPv4Network, help="Accept clients only from this IPv4 subnet")
    args = parser.parse_args()

    root = args.root.resolve()
    try:
        tracks, files = scan(root, list(dict.fromkeys(args.artist)))
    except (OSError, ValueError) as error:
        parser.error(str(error))
    with LibraryServer((args.bind, args.port), LibraryHandler) as server:
        server.root = root
        server.catalog = json.dumps({"version": 1, "tracks": tracks}, ensure_ascii=False).encode()
        server.files = files
        server.client_network = args.client_network
        print(f"Serving {len(tracks)} tracks at http://{args.bind}:{server.server_port}/catalog.json", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
