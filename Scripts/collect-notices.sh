#!/bin/sh
# Collects upstream LICENSE, COPYING, UNLICENSE, and NOTICE files from checked-out
# grammar sources in .build/sources into a single THIRD_PARTY_NOTICES.txt file.
# Usage:
#   sh Scripts/collect-notices.sh [--filter=a,b] [output-path]
set -eu

ROOT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
MANIFEST="$ROOT_DIR/grammars.json"
BUILD_DIR="$ROOT_DIR/.build"
SRC_CACHE="$BUILD_DIR/sources"
OUT="$BUILD_DIR/THIRD_PARTY_NOTICES.txt"
FILTER=""

for arg in "$@"; do
  case "$arg" in
    --filter=*)
      FILTER="${arg#*=}"
      ;;
    -h | --help)
      echo "Usage: sh Scripts/collect-notices.sh [--filter=a,b] [output-path]"
      exit 0
      ;;
    -*)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
    *)
      OUT="$arg"
      ;;
  esac
done

mkdir -p "$(dirname -- "$OUT")"

python3 - "$MANIFEST" "$SRC_CACHE" "$FILTER" "$ROOT_DIR/LICENSE" >"$OUT" <<'PY'
import hashlib
import json
import os
import sys

manifest_path, src_cache, filter_csv, own_license_path = sys.argv[1:5]
data = json.load(open(manifest_path, encoding="utf-8"))
filt = set(x.strip() for x in filter_csv.split(",") if x.strip()) if filter_csv else None

repos = {}
for g in data["grammars"]:
    if filt is not None and g["name"] not in filt:
        continue
    key = (g["repo"], g["rev"])
    if key not in repos:
        repos[key] = {
            "repo": g["repo"],
            "ref": g["ref"],
            "rev": g["rev"],
            "license": g["license"],
            "names": [],
            "subdirs": set(),
        }
    repos[key]["names"].append(g["name"])
    if g.get("subdir"):
        repos[key]["subdirs"].add(g["subdir"])

if not repos:
    sys.stderr.write(f"Error: no grammars matched filter '{filter_csv}'.\n")
    sys.exit(1)

MIT_FALLBACK_TEXT = """Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE."""


def is_notice_file(filename):
    upper = filename.upper()
    return any(upper.startswith(prefix) for prefix in ("LICEN", "COPYING", "NOTICE", "UNLICENSE"))


print("NibTreeSitterGrammars — Third-Party Licenses and Notices")
print("================================================================================")
print("")
print("Build scripts and packaging metadata in nib-tree-sitter-grammars are licensed")
print("under 0BSD (reproduced below). The pre-compiled NibTreeSitterGrammars.xcframework")
print("binary bundles parser and scanner code from the upstream repositories listed in")
print("this file, together with their upstream license and NOTICE texts.")
print("")
if os.path.isfile(own_license_path):
    print("--- nib-tree-sitter-grammars LICENSE (0BSD) ---")
    print(open(own_license_path, encoding="utf-8").read().strip())
    print("")

for (_, _), info in sorted(repos.items(), key=lambda kv: kv[0][0].lower()):
    repo = info["repo"]
    rev = info["rev"]
    repo_key = hashlib.sha256(f"{repo}@{rev}".encode("utf-8")).hexdigest()[:16]
    repo_dir = os.path.join(src_cache, repo_key)
    if not os.path.isdir(repo_dir):
        sys.stderr.write(f"Error: missing cached source directory {repo_dir} for {repo}@{rev}\n")
        sys.exit(1)

    notice_paths = []
    for entry in sorted(os.listdir(repo_dir)):
        full = os.path.join(repo_dir, entry)
        if os.path.isfile(full) and is_notice_file(entry):
            notice_paths.append((entry, full))

    for subdir in sorted(info["subdirs"]):
        sub_path = os.path.join(repo_dir, subdir)
        if os.path.isdir(sub_path):
            for entry in sorted(os.listdir(sub_path)):
                full = os.path.join(sub_path, entry)
                if os.path.isfile(full) and is_notice_file(entry):
                    notice_paths.append((f"{subdir}/{entry}", full))

    print("================================================================================")
    print(f"Repository: {repo}")
    print(f"Grammars:   {', '.join(sorted(info['names']))}")
    print(f"Ref / Rev:  {info['ref']} ({rev})")
    print(f"License:    {info['license']}")
    print("================================================================================")
    print("")

    if notice_paths:
        for rel_name, full_path in notice_paths:
            print(f"--- {rel_name} ---")
            text = open(full_path, encoding="utf-8", errors="replace").read().strip()
            print(text)
            print("")
    else:
        author = None
        pkg_license = None
        for meta_file in ("package.json", "tree-sitter.json"):
            meta_path = os.path.join(repo_dir, meta_file)
            if os.path.isfile(meta_path):
                try:
                    meta = json.load(open(meta_path, encoding="utf-8"))
                    if meta_file == "package.json":
                        author = author or meta.get("author")
                        pkg_license = pkg_license or meta.get("license")
                    else:
                        md = meta.get("metadata", {})
                        pkg_license = pkg_license or md.get("license")
                        if not author and md.get("authors"):
                            author = ", ".join(
                                a.get("name", "") for a in md["authors"] if isinstance(a, dict) and a.get("name")
                            )
                except Exception:
                    pass
        print("--- Metadata Notice (no standalone LICENSE file in upstream commit) ---")
        if author:
            print(f"Author: {author}")
        print(f"Declared license: {pkg_license or info['license']}")
        if (pkg_license or info["license"]) == "MIT":
            print("")
            print(MIT_FALLBACK_TEXT)
        print("")
PY

echo "Collected third-party notices into $OUT"
