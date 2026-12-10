"""Build a Roku sideload ZIP pointed at a library host."""

import argparse
import json
from pathlib import Path
from urllib.parse import urlsplit
from zipfile import ZIP_DEFLATED, ZipFile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("server", nargs="?", help="Base URL of an alternate host")
    parser.add_argument("--cloud", action="store_true", help="Use sign-in and online streaming with an alternate HTTPS origin")
    args = parser.parse_args()
    cloud = args.cloud or args.server is None
    server = args.server or "https://www.sufferingjukebox.stream"
    try:
        url = urlsplit(server)
        if (url.scheme not in ("http", "https") or not url.hostname or url.username or url.password
                or url.query or url.fragment or url.path not in ("", "/") or url.port == 0
                or any(character.isspace() or ord(character) < 32 for character in server)):
            raise ValueError("Use the library's HTTP or HTTPS origin, including its port if needed.")
        if cloud and url.scheme != "https":
            raise ValueError("The sign-in origin must use HTTPS.")
    except ValueError as error:
        parser.error(str(error))

    root = Path(__file__).resolve().parent
    channel = root / "channel"
    output = root / "dist" / "suffering-jukebox-roku.zip"
    output.parent.mkdir(exist_ok=True)
    with ZipFile(output, "w", ZIP_DEFLATED) as package:
        package.write(channel / "manifest", "manifest")
        for directory in ("components", "source", "images"):
            for path in sorted((channel / directory).iterdir()):
                if path.is_file():
                    package.write(path, path.relative_to(channel).as_posix())
        package.writestr("config.json", json.dumps({"server": server.rstrip("/"), "cloud": cloud}))
    print(output)


if __name__ == "__main__":
    main()
