#!/bin/bash

pane=$(tmux list-panes -F "#{pane_id} #{@claude_sidebar}" | awk '$2 == "1" {print $1; exit}')

if [ -n "$pane" ]; then
  if [ "$(tmux display -p -t "$pane" "#{window_zoomed_flag}")" -eq 1 ]; then
    tmux resize-pane -t "$pane" -Z
  fi
  tmux select-pane -t "$pane"
  tmux resize-pane -t "$pane" -x "$(($(tmux display -p "#{window_width}") / 4))"
else
  tmux split-window -h -p 25 -c "#{pane_current_path}" -e "NODE_EXTRA_CA_CERTS=$HOME/netskope/netskope-cert-bundle.pem" claude
  tmux set-option -p @claude_sidebar 1
fi
