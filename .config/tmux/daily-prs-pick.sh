#!/usr/bin/env bash
# daily-prs-pick.sh — single-select a PR, then split the caller pane and run
# `claude` with the pr-review skill on the chosen URL.
# Invoked from daily-prs via `tmux display-popup -E`.
set -euo pipefail

list="${1:-}"
caller="${2:-}"
[ -z "$list" ] && { echo "usage: $0 <picks-tsv> <caller-pane>" >&2; exit 2; }

if [ ! -s "$list" ]; then
  echo "No PRs to pick."
  read -r -s -n1 -t 2 _ || true
  exit 0
fi

# TSV columns: repo \t num \t title \t created_age \t updated_age \t tag \t url
# Render col 1 in fzf as: "repo #num — title  (opened X • updated Y) [tag]"
# Keep the URL in col 2 (hidden) so we can pull it back out after selection.
picked=$(
  awk -F'\t' '{
    printf "%s #%s \xe2\x80\x94 %s  (opened %s \xe2\x80\xa2 updated %s) [%s]\t%s\n",
      $1, $2, $3, $4, $5, $6, $7
  }' "$list" \
    | fzf --no-sort --reverse --no-multi \
        --with-nth=1 --delimiter=$'\t' \
        --prompt="pr> " --pointer="▶" \
        --header="enter: review · esc: cancel" \
        --border
) || exit 0

[ -z "$picked" ] && exit 0
url=$(printf '%s' "$picked" | awk -F'\t' '{print $2}')
[ -z "$url" ] && exit 0

open "$url"

# Slash-command form rather than natural language: this is treated as a
# user-invoked skill, which skips the "allow this skill?" prompt that fires
# when the model invokes a skill on its own.
prompt="/pr-review $url"

settings="$HOME/projects/.claude/settings.json"
cmd="claude --settings $(printf '%q' "$settings") $(printf '%q' "$prompt")"

if [ -n "$caller" ]; then
  tmux send-keys -t "$caller" "cd ~/projects && $cmd" Enter
else
  tmux send-keys "cd ~/projects && $cmd" Enter
fi
