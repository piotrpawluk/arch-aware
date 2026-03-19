#!/bin/bash
# arch-aware: SessionStart hook
# Injects architecture context into Claude's session at startup.
# Output goes to additionalContext — Claude sees it from the first message.

ARCH_DOC="docs/architecture.md"
ARCH_CONFIG=".arch-aware/config.json"
ADD_CONFIG=".add/config.json"
LAST_SCAN=".arch-aware/last-scan.json"

# Build the context object
CONTEXT=""

# Check if architecture map exists
if [ -f "$ARCH_DOC" ]; then
  # Get a condensed version — first 80 lines or the whole thing if shorter
  ARCH_SUMMARY=$(head -80 "$ARCH_DOC")
  CONTEXT="## Architecture Context (auto-injected by arch-aware plugin)\n\n"
  CONTEXT+="$ARCH_SUMMARY\n\n"
  
  # Add staleness warning
  if [ -f "$LAST_SCAN" ]; then
    SCAN_TIME=$(cat "$LAST_SCAN" 2>/dev/null | grep -oP '"timestamp"\s*:\s*"\K[^"]+' || echo "unknown")
    CONTEXT+="_Last architecture scan: ${SCAN_TIME}. Run /arch-aware:scan to refresh._\n\n"
  fi
else
  CONTEXT="## Architecture Awareness\n\n"
  CONTEXT+="No architecture map found. Run \`/arch-aware:init\` to set up architecture awareness.\n\n"
fi

# Add boundary rules summary if config exists
if [ -f "$ARCH_CONFIG" ]; then
  BOUNDARY_COUNT=$(grep -c '"cannotImport"' "$ARCH_CONFIG" 2>/dev/null || echo "0")
  CRITICAL_COUNT=$(grep -c '"name"' "$ARCH_CONFIG" 2>/dev/null || echo "0")
  CONTEXT+="**Boundary rules active**: ${BOUNDARY_COUNT} | **Critical paths tracked**: ${CRITICAL_COUNT}\n"
fi

# Detect ADD maturity level
if [ -f "$ADD_CONFIG" ]; then
  MATURITY=$(grep -oP '"maturity"\s*:\s*"\K[^"]+' "$ADD_CONFIG" 2>/dev/null || echo "unknown")
  CONTEXT+="**ADD maturity**: ${MATURITY} — architecture enforcement scaled accordingly.\n"
fi

# Output as JSON with additionalContext
echo "{\"additionalContext\": \"$(echo -e "$CONTEXT" | sed 's/"/\\"/g' | tr '\n' ' ')\"}"

exit 0
