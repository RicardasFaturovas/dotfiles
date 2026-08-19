#!/usr/bin/env bash
# Scan the focused pane's scrollback for URLs, fzf-pick, open in browser.
# Bound in config.toml: [[keys.command]] key = "prefix+o", type = "popup"
# Ported from ../tmux/url-pick.sh (tmux capture-pane -> herdr pane read).
set -euo pipefail

workspace="${HERDR_WORKSPACE_ID:-}"
[ -z "$workspace" ] && { echo "must run inside herdr" >&2; exit 2; }

# Assumes the pane focused right before this popup opened still reports
# focused=true. Verify this holds once tested interactively.
pane=$(herdr pane list --workspace "$workspace" | jq -r '.result.panes[] | select(.focused==true) | .pane_id' | head -1)
[ -z "$pane" ] && { echo "no focused pane found" >&2; read -r -s -n1 -t 2 _ || true; exit 0; }

# NOTE: BSD /usr/bin/grep mis-handles complex negated bracket classes combined
# with [:space:] on UTF-8 input — returns 0 matches silently. Keep the class
# minimal and strip trailing punctuation with sed instead.
urls=$(
  herdr pane read "$pane" --source recent-unwrapped --format text \
    | /usr/bin/grep -oE 'https?://[^[:space:]]+' \
    | sed -E 's/[].,;:!?)>"`'"'"']+$//' \
    | tail -r \
    | awk '!seen[$0]++' \
    || true
)

if [ -z "$urls" ]; then
  echo "No URLs found in pane scrollback."
  read -r -s -n1 -t 2 _ || true
  exit 0
fi

picked=$(printf '%s\n' "$urls" | fzf \
  --multi --no-sort --reverse \
  --prompt="url> " --pointer="▶" --marker="✓" \
  --header="tab: toggle · enter: open · esc: cancel" \
  --border) || exit 0

[ -z "$picked" ] && exit 0
printf '%s\n' "$picked" | xargs -n1 open
