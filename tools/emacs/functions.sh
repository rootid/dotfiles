#!/usr/bin/env zsh

# Emacs 31's bundled libgccjit passes clang an invalid macOS version (18.0) on
# macOS 27. Exported here so runs that skip the init file (emacs -Q) work too.
# Applies to every compiler started from this shell, not just Emacs.
export MACOSX_DEPLOYMENT_TARGET=26.0

# Emacs client/server. The server runs inside the GUI Emacs.app
# (server-start in basic.org); emacsclient opens frames onto it.

function go_emacs_server_status() {
  if emacsclient -e t >/dev/null 2>&1; then
    echo "Emacs server: running"
  else
    echo "Emacs server: not running"
    return 1
  fi
}

# Start Emacs.app (which runs server-start) and wait until the socket answers
function go_emacs_server_start() {
  emacsclient -e t >/dev/null 2>&1 && return 0
  open -a Emacs
  local i
  for i in {1..60}; do
    emacsclient -e t >/dev/null 2>&1 && return 0
    sleep 1
  done
  echo "Emacs server did not start within 60s" >&2
  return 1
}

# New GUI frame, optionally visiting files: go_emacs_client [-s NAME] [file...]
# Without -s it uses the GUI Emacs.app server; with -s it uses (and starts)
# the named daemon NAME.
function go_emacs_client() {
  if [[ $1 == -s ]]; then
    local name=$2
    [[ -n $name ]] || { echo "usage: go_emacs_client [-s NAME] [file...]" >&2; return 1; }
    shift 2
    go_emacs_daemon_start "$name" >/dev/null || return 1
    emacsclient -s "$name" -n -c "$@"
  else
    go_emacs_server_start || return 1
    emacsclient -n -c "$@"
  fi
}

# Named daemons: one headless Emacs per context (e.g. gtd, code), each with
# its own socket in $TMPDIR/emacs$UID/NAME. Init can branch on (daemonp),
# which returns NAME.

# Start a named daemon (returns once init has finished): go_emacs_daemon_start NAME
function go_emacs_daemon_start() {
  local name=$1
  [[ -n $name ]] || { echo "usage: go_emacs_daemon_start NAME" >&2; return 1; }
  local log="${TMPDIR%/}/emacs-daemon-$name.log"
  if emacsclient -s "$name" -e t >/dev/null 2>&1; then
    echo "Emacs daemon '$name': already running"
    return 0
  fi
  if ! emacs --daemon="$name" >"$log" 2>&1; then
    echo "Emacs daemon '$name' failed to start, see $log" >&2
    echo "(debug with: emacs --daemon=$name --debug-init)" >&2
    return 1
  fi
  echo "Emacs daemon '$name': started"
}

# Stop a named daemon: go_emacs_daemon_stop NAME
# Refuses (and lists them) while file buffers have unsaved changes: a daemon
# has no frame to show save-buffers-kill-emacs's prompt, and kill-emacs
# would discard them silently.
function go_emacs_daemon_stop() {
  local name=$1
  [[ -n $name ]] || { echo "usage: go_emacs_daemon_stop NAME" >&2; return 1; }
  if ! emacsclient -s "$name" -e t >/dev/null 2>&1; then
    echo "Emacs daemon '$name': not running"
    return 0
  fi
  local unsaved
  unsaved=$(emacsclient -s "$name" -e '(mapconcat (function buffer-name)
    (seq-filter (lambda (b) (and (buffer-file-name b) (buffer-modified-p b)))
                (buffer-list)) " ")')
  if [[ ${(Q)unsaved} != "" ]]; then
    echo "Emacs daemon '$name': not stopped, unsaved buffers: ${(Q)unsaved}" >&2
    return 1
  fi
  # The connection drops as Emacs exits, so emacsclient's own status is noise
  emacsclient -s "$name" -e '(kill-emacs)' >/dev/null 2>&1
  echo "Emacs daemon '$name': stopped"
}

# List Emacs servers by socket, and whether each one still answers
function go_emacs_daemon_list() {
  local dir="${TMPDIR%/}/emacs$UID" sock
  local -a socks=("$dir"/*(N=))
  if (( ${#socks} == 0 )); then
    echo "No Emacs servers"
    return 0
  fi
  for sock in $socks; do
    if emacsclient -s "${sock:t}" -e t >/dev/null 2>&1; then
      echo "${sock:t}: running"
    else
      echo "${sock:t}: stale socket (no Emacs answering)"
    fi
  done
}
