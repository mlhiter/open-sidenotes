#!/bin/bash

# Update version script for Xcode project
# Usage: ./scripts/update-version.sh <new_version>

set -e

if [ -z "$1" ]; then
  echo "Usage: $0 <new_version>"
  echo "Example: $0 1.0.0"
  exit 1
fi

NEW_VERSION="$1"
PROJECT_FILE="open-sidenotes.xcodeproj/project.pbxproj"

echo "Updating MARKETING_VERSION to $NEW_VERSION in $PROJECT_FILE..."

# Update MARKETING_VERSION only in the main app target's XCBuildConfiguration blocks
python3 - "$PROJECT_FILE" "$NEW_VERSION" <<'PY'
import re
import sys
from pathlib import Path

project_path = Path(sys.argv[1])
new_version = sys.argv[2]
content = project_path.read_text(encoding="utf-8")

block_pattern = re.compile(
    r"([ \t]*[A-F0-9]+ /\* (?:Debug|Release) \*/ = \{\n"
    r"[ \t]*isa = XCBuildConfiguration;\n"
    r"[ \t]*buildSettings = \{.*?\n[ \t]*\};\n"
    r"[ \t]*name = (?:Debug|Release);\n"
    r"[ \t]*\};)",
    re.DOTALL,
)

updated = 0

def replace_block(match):
    global updated
    block = match.group(1)
    if 'PRODUCT_BUNDLE_IDENTIFIER = "com.mlhiter.open-sidenotes";' not in block:
        return block
    new_block, count = re.subn(
        r"(MARKETING_VERSION = )[^;]+(;)",
        rf"\g<1>{new_version}\2",
        block,
        count=1,
    )
    if count != 1:
        raise SystemExit("Failed to locate MARKETING_VERSION in main app build configuration")
    updated += 1
    return new_block

new_content = block_pattern.sub(replace_block, content)
if updated != 2:
    raise SystemExit(f"Expected to update 2 main app configurations, updated {updated}")

project_path.write_text(new_content, encoding="utf-8")
PY

echo "✅ Version updated successfully!"
echo ""
echo "Updated lines:"
grep -n "MARKETING_VERSION = $NEW_VERSION;" "$PROJECT_FILE" | head -2
