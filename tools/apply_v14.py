#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Apply the v14 message-tab root refactor (replaces the generated v13 MenkouTabBar.m)."""
import hashlib
import pathlib
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
URL = "https://aka.doubaocdn.com/s/snlbNQspzJ"
EXPECTED = "e14cc75c4ffb177f31387435f897c8ca508acb22cbb0f6be3ea6dd1a94322e91"


def main():
    p = ROOT / "tweak" / "MenkouTabBar.m"
    s = p.read_text(encoding="utf-8")
    if "MenkouMessageRootViewController" in s:
        print("[apply_v14] MenkouTabBar.m already v14")
        return
    data = urllib.request.urlopen(URL, timeout=60).read()
    digest = hashlib.sha256(data).hexdigest()
    assert digest == EXPECTED, digest
    text = data.decode("utf-8")
    assert "MenkouMessageRootViewController" in text
    assert "MenkouMessageNavigationController" in text
    p.write_text(text, encoding="utf-8")
    print("[apply_v14] MenkouTabBar.m replaced with v14", len(text))


if __name__ == "__main__":
    main()
