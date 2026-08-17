#!/usr/bin/env bash
# Scan the caller pane's scrollback for URLs, fzf-pick, open in browser.
# Bound in tmux.conf:
#   bind-key o run-shell "tmux display-popup -E -w 80% -h 70% '~/.config/tmux/url-pick.sh #{pane_id}'"
set -euo pipefail

pane="${1:-}"
[ -z "$pane" ] && { echo "usage: url-pick.sh <pane-id>" >&2; exit 2; }

# NOTE: BSD /usr/bin/grep mis-handles complex negated bracket classes combined
# with [:space:] on UTF-8 input — returns 0 matches silently. Keep the class
# minimal and strip trailing punctuation with sed instead.
urls=$(
  /usr/bin/grep -oE 'https?://[^[:space:]]+' <(tmux capture-pane -p -J -t "$pane") \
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
