#!/usr/bin/env bash
set -e

SKILLS_DIR="$HOME/.claude/skills"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/skills"
PLACEHOLDER="/Users/fatihan/.claude/skills"

echo "mobile-skill-kit — installing to $SKILLS_DIR"
echo ""

# Create target directory
mkdir -p "$SKILLS_DIR"

# Copy all skill files, replacing hardcoded paths with the user's actual path
find "$REPO_DIR" -name "SKILL.md" | while read -r src; do
    relative="${src#$REPO_DIR/}"
    dest="$SKILLS_DIR/$relative"
    mkdir -p "$(dirname "$dest")"
    sed "s|$PLACEHOLDER|$SKILLS_DIR|g" "$src" > "$dest"
done

echo "✓ Skills installed to $SKILLS_DIR"
echo ""

# CLAUDE.md merge
CLAUDE_MD="$HOME/.claude/CLAUDE.md"
TEMPLATE="$REPO_DIR/../CLAUDE.md.example"

if [ ! -f "$CLAUDE_MD" ]; then
    sed "s|$PLACEHOLDER|$SKILLS_DIR|g" "$TEMPLATE" > "$CLAUDE_MD"
    echo "✓ CLAUDE.md created at $CLAUDE_MD"
else
    echo "⚠  CLAUDE.md already exists at $CLAUDE_MD"
    echo "   Review CLAUDE.md.example and merge the rules you want manually."
    echo "   Key sections to add: 'When to Invoke Which Skill' table, Architecture Rules."
fi

echo ""
echo "Done. Open a new Claude Code session to activate."
