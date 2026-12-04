#!/usr/bin/env zsh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
export TORRENTCORE_SCRIPT_DIR="${SCRIPT_DIR}"
source "${SCRIPT_DIR}/lib/torrentcore-common.zsh"
tc_load_env_file

LOG_DIR="${TORRENTCORE_LAUNCH_AGENT_LOG_DIR}"
CONSOLE_LOG="${LOG_DIR}/LaunchAgents.console.log"
ERROR_LOG="${LOG_DIR}/LaunchAgents.errors.log"
TARGET_DIR="${TORRENTCORE_LAUNCH_AGENT_TARGET_DIR}"
LAUNCHD_DOMAIN="$(tc_launchd_domain)"

typeset -A LABELS
LABELS=(
  service "${TORRENTCORE_SERVICE_LAUNCH_LABEL}"
  webui2 "${TORRENTCORE_WEBUI2_LAUNCH_LABEL}"
)

typeset -A DISPLAY_NAMES
DISPLAY_NAMES=(
  service "TorrentCore.Service"
  webui2 "TorrentCore.WebUI2"
)

typeset -A PLISTS
PLISTS=(
  service "${TARGET_DIR}/${TORRENTCORE_SERVICE_LAUNCH_LABEL}.plist"
  webui2 "${TARGET_DIR}/${TORRENTCORE_WEBUI2_LAUNCH_LABEL}.plist"
)

usage() {
  cat <<'EOF'
Usage:
  ManageTorrentCoreLaunchAgents.zsh <start|stop|restart> <all|service|webui2>
EOF
}

log_line() {
  local message="$1"
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') ${message}"
  echo "$line" | tee -a "$CONSOLE_LOG" >/dev/null
}

run_launchctl() {
  "$@" >>"$CONSOLE_LOG" 2>>"$ERROR_LOG"
}

normalize_target() {
  local target="${1:l}"

  case "$target" in
    all)
      echo "all"
      ;;
    service|torrentcore.service)
      echo "service"
      ;;
    webui2|torrentcore.webui2|web2)
      echo "webui2"
      ;;
    *)
      return 1
      ;;
  esac
}

is_loaded() {
  local key="$1"
  launchctl print "$LAUNCHD_DOMAIN/${LABELS[$key]}" >/dev/null 2>&1
}

current_state() {
  local key="$1"
  launchctl print "$LAUNCHD_DOMAIN/${LABELS[$key]}" 2>/dev/null |
    awk -F'= ' '/^\tstate = / {print $2; exit}'
}

current_pid() {
  local key="$1"
  launchctl print "$LAUNCHD_DOMAIN/${LABELS[$key]}" 2>/dev/null |
    awk -F'= ' '/^\tpid = / {print $2; exit}'
}

last_exit_code() {
  local key="$1"
  launchctl print "$LAUNCHD_DOMAIN/${LABELS[$key]}" 2>/dev/null |
    awk -F'= ' '/^\tlast exit code = / {print $2; exit}'
}

wait_for_running() {
  local key="$1"
  local display_name="${DISPLAY_NAMES[$key]}"
  local state=""
  local pid=""
  local exit_code=""
  local attempt

  for attempt in {1..80}; do
    state="$(current_state "$key")"
    pid="$(current_pid "$key")"
    if [[ "$state" == "running" && -n "$pid" ]]; then
      return 0
    fi

    sleep 0.5
  done

  exit_code="$(last_exit_code "$key")"
  log_line "${display_name} did not reach running state. Last state: ${state:-unavailable}; pid: ${pid:-none}; last exit: ${exit_code:-unavailable}"
  return 1
}

start_service() {
  local key="$1"
  local label="${LABELS[$key]}"
  local plist="${PLISTS[$key]}"
  local display_name="${DISPLAY_NAMES[$key]}"

  if [[ ! -f "$plist" ]]; then
    log_line "Start failed for ${display_name}: plist not found at ${plist}"
    return 1
  fi

  log_line "Starting ${display_name}"
  run_launchctl launchctl enable "$LAUNCHD_DOMAIN/$label" || true

  if ! is_loaded "$key"; then
    run_launchctl launchctl bootstrap "$LAUNCHD_DOMAIN" "$plist"
  fi

  # Start starts the job only when it is not running. bootstrap already starts it (KeepAlive and RunAtLoad), and
  # kickstart -k after it launched a second copy that could leave the first running outside launchd.
  run_launchctl launchctl kickstart "$LAUNCHD_DOMAIN/$label"
  wait_for_running "$key"
  log_line "${display_name} start complete"
}

stop_service() {
  local key="$1"
  local label="${LABELS[$key]}"
  local plist="${PLISTS[$key]}"
  local display_name="${DISPLAY_NAMES[$key]}"

  log_line "Stopping ${display_name}"
  run_launchctl launchctl bootout "$LAUNCHD_DOMAIN" "$plist" || true
  run_launchctl launchctl disable "$LAUNCHD_DOMAIN/$label" || true
  log_line "${display_name} stop complete"
}

restart_service() {
  local key="$1"
  local label="${LABELS[$key]}"
  local plist="${PLISTS[$key]}"
  local display_name="${DISPLAY_NAMES[$key]}"

  if [[ ! -f "$plist" ]]; then
    log_line "Restart failed for ${display_name}: plist not found at ${plist}"
    return 1
  fi

  log_line "Restarting ${display_name}"
  run_launchctl launchctl enable "$LAUNCHD_DOMAIN/$label" || true

  # kickstart -k restarts only a job that was already loaded. A job that was not loaded is started by bootstrap
  # (KeepAlive and RunAtLoad); a plain kickstart then starts it only if it is not running yet.
  if is_loaded "$key"; then
    run_launchctl launchctl kickstart -k "$LAUNCHD_DOMAIN/$label"
  else
    run_launchctl launchctl bootstrap "$LAUNCHD_DOMAIN" "$plist"
    run_launchctl launchctl kickstart "$LAUNCHD_DOMAIN/$label"
  fi
  wait_for_running "$key"
  log_line "${display_name} restart complete"
}

if [[ $# -ne 2 ]]; then
  usage
  exit 1
fi

mkdir -p "$LOG_DIR"

action="${1:l}"
target="$(normalize_target "$2")" || {
  usage
  exit 1
}

typeset -a service_keys
if [[ "$target" == "all" ]]; then
  has_webui2=false
  [[ -f "${PLISTS[webui2]}" ]] && has_webui2=true
  case "$action" in
    stop)
      if [[ "$has_webui2" == true ]]; then
        service_keys=(webui2 service)
      else
        service_keys=(service)
      fi
      ;;
    start|restart)
      if [[ "$has_webui2" == true ]]; then
        service_keys=(service webui2)
      else
        service_keys=(service)
      fi
      ;;
    *)
      service_keys=(service)
      ;;
  esac
else
  service_keys=("$target")
fi

for key in "${service_keys[@]}"; do
  case "$action" in
    start)
      start_service "$key"
      ;;
    stop)
      stop_service "$key"
      ;;
    restart)
      restart_service "$key"
      ;;
    *)
      usage
      exit 1
      ;;
  esac
done
