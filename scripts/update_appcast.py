#!/usr/bin/env python3
"""Adds a release to appcast.xml, the feed Sparkle checks for updates.

    update_appcast.py <appcast.xml> <version> <build> <download url> <sparkle signature attributes> <README.md>

The signature attributes are what Sparkle's sign_update prints for the zip, for example
  sparkle:edSignature="..." length="1234"
The release notes shown in the update window come from the README's "### <version>" section.
"""
import html
import re
import sys
from email.utils import formatdate
from pathlib import Path

REPO = "https://github.com/orangemacdotcom/AgentCLI"
MIN_MACOS = "13.0"

HEADER = """<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>Agent CLI</title>
    <link>{repo}</link>
    <description>Updates for Agent CLI</description>
    <language>en</language>
""".format(repo=REPO)
FOOTER = """  </channel>
</rss>
"""


def inline(text: str) -> str:
    """Escapes text and turns **bold**, `code` and [links](url) into HTML."""
    text = html.escape(text, quote=False)
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"`(.+?)`", r"<code>\1</code>", text)
    text = re.sub(r"\[(.+?)\]\((.+?)\)", r'<a href="\2">\1</a>', text)
    return text


def release_notes(readme: Path, version: str) -> str:
    lines = readme.read_text().splitlines()
    try:
        start = lines.index(f"### {version}") + 1
    except ValueError:
        return f"<p>Agent CLI {html.escape(version)}</p>"
    items = []
    for line in lines[start:]:
        if line.startswith("#"):
            break
        if line.startswith("- "):
            items.append(f"<li>{inline(line[2:])}</li>")
    return "<ul>" + "".join(items) + "</ul>" if items else f"<p>Agent CLI {html.escape(version)}</p>"


def main() -> None:
    appcast, version, build, url, signature, readme = sys.argv[1:7]
    path = Path(appcast)
    items = ""
    if path.exists():
        existing = path.read_text()
        items = "".join(re.findall(r"    <item>.*?</item>\n", existing, flags=re.S))
        # Publishing the same build twice replaces its entry.
        items = "".join(i for i in re.findall(r"    <item>.*?</item>\n", items, flags=re.S)
                        if f"<sparkle:version>{build}</sparkle:version>" not in i)
    item = f"""    <item>
      <title>Version {html.escape(version)}</title>
      <pubDate>{formatdate(localtime=False, usegmt=True)}</pubDate>
      <sparkle:version>{html.escape(build)}</sparkle:version>
      <sparkle:shortVersionString>{html.escape(version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{MIN_MACOS}</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>{REPO}/releases/tag/v{html.escape(version)}</sparkle:fullReleaseNotesLink>
      <description><![CDATA[{release_notes(Path(readme), version)}]]></description>
      <enclosure url="{html.escape(url)}" type="application/octet-stream" {signature.strip()} />
    </item>
"""
    path.write_text(HEADER + item + items + FOOTER)


if __name__ == "__main__":
    main()
