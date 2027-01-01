#!/bin/bash
# Installs the pinned XcodeGen into .tools and verifies its checksum.
set -euo pipefail
version=2.49.1
sha256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
mkdir -p .tools
curl -fsSL --retry 3 -o .tools/xcodegen.zip \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
echo "$sha256  .tools/xcodegen.zip" | shasum -a 256 -c -
unzip -qo .tools/xcodegen.zip -d .tools
