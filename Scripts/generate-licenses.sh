#!/bin/sh
# Regenerates THIRD_PARTY_LICENSES.md directly from grammars.json.
set -eu

ROOT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
MANIFEST="$ROOT_DIR/grammars.json"
OUT="$ROOT_DIR/THIRD_PARTY_LICENSES.md"

python3 - "$MANIFEST" >"$OUT" <<'PY'
import json, sys

data = json.load(open(sys.argv[1]))
seen = {}
for g in data["grammars"]:
    repo = g["repo"]
    if repo not in seen:
        seen[repo] = {
            "names": [],
            "ref": g["ref"],
            "rev": g["rev"][:12],
            "license": g["license"],
        }
    seen[repo]["names"].append(g["name"])

print("# Third-Party Licenses")
print("")
print("Build scripts and packaging metadata in this repository are licensed under [0BSD](LICENSE).")
print("The pre-compiled `NibTreeSitterGrammars.xcframework` binary bundles parser and scanner code")
print("from the following upstream Tree-sitter grammar repositories. Full upstream copyright")
print("notices, license texts, and `NOTICE` files are collected into `THIRD_PARTY_NOTICES.txt`")
print("inside each `NibTreeSitterGrammars.xcframework` release archive and attached to each")
print("GitHub Release.")
print("")
print("| Grammar(s) | Upstream Repository | Ref | Commit | License |")
print("| :--- | :--- | :--- | :--- | :--- |")
for repo in sorted(seen.keys()):
    info = seen[repo]
    names = ", ".join(f"`{n}`" for n in sorted(info["names"]))
    print(f"| {names} | <{repo}> | `{info['ref']}` | `{info['rev']}` | {info['license']} |")
PY

echo "Generated $OUT"
