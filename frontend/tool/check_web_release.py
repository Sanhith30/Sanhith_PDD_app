"""Check static web entry points and prevent publishing private project files."""
from html.parser import HTMLParser
import json
from pathlib import Path
import sys
from urllib.parse import urlsplit


class EntryPage(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []

    def handle_starttag(self, tag, attrs):
        for attr, value in attrs:
            if attr in {"src", "href"} and value:
                self.links.append((tag, value))


def check(root, base):
    files = [file for file in root.rglob("*") if file.is_file()]
    for file in files:
        name = file.name.lower()
        if (name.startswith(".env") or name in {"key.properties", "google-services.json"}
                or file.suffix.lower() in {".db", ".sqlite", ".jks", ".keystore", ".pem", ".p12",
                                          ".py", ".pkl", ".h5", ".map"}):
            raise SystemExit(f"Unexpected file in web release: {file.relative_to(root)}")

    required = {"favicon.png", "startup.js", "flutter_bootstrap.js", "main.dart.js"}
    for page, tag in (("index.html", "base"), ("404.html", "a")):
        parser = EntryPage()
        parser.feed((root / page).read_text(encoding="utf-8"))
        if (tag, base) not in parser.links:
            raise SystemExit(f"Incorrect app path in {page}. Expected {base}")
        for _, link in parser.links:
            url = urlsplit(link)
            if url.scheme or url.netloc or not url.path or url.path == base:
                continue
            required.add(url.path.removeprefix(base))
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    required.update(item["src"] for item in manifest["icons"])
    for name in sorted(required):
        target = (root / name).resolve()
        if not target.is_relative_to(root) or not target.is_file() or not target.stat().st_size:
            raise SystemExit(f"Missing or invalid public asset: {name}")
    print(f"Checked {len(files)} public files and {len(required)} linked assets.")


if __name__ == "__main__":
    check(Path(sys.argv[1]).resolve(), sys.argv[2])
