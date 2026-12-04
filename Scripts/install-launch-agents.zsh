#!/usr/bin/env zsh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
export TORRENTCORE_SCRIPT_DIR="${SCRIPT_DIR}"
source "${SCRIPT_DIR}/lib/torrentcore-common.zsh"
tc_load_env_file

SERVICE_TEMPLATE="${SCRIPT_DIR}/com.torrentcore.service.plist"
WEBUI2_TEMPLATE="${SCRIPT_DIR}/com.torrentcore.webui2.plist"
WEBUI2_APP="${HOME}/Applications/TorrentCore/TorrentCoreWebUI2.app"
TARGET_DIR="${TORRENTCORE_LAUNCH_AGENT_TARGET_DIR}"
LOG_DIR="${TORRENTCORE_LAUNCH_AGENT_LOG_DIR}"
LAUNCHD_DOMAIN="$(tc_launchd_domain)"

service_program_path="$(tc_service_program_path)"
webui2_program_path="$(tc_webui2_program_path)"
service_working_directory="${service_program_path:h}"
webui2_working_directory="${webui2_program_path:h}"
service_target_plist="${TARGET_DIR}/${TORRENTCORE_SERVICE_LAUNCH_LABEL}.plist"
# The legacy Blazor WebUI is retired; "all" removes its LaunchAgent when one is still installed.
legacy_webui_label="com.torrentcore.webui"
legacy_webui_target_plist="${TARGET_DIR}/${legacy_webui_label}.plist"
webui2_target_plist="${TARGET_DIR}/${TORRENTCORE_WEBUI2_LAUNCH_LABEL}.plist"

usage() {
  cat <<'EOF'
Usage:
  install-launch-agents.zsh [all|service|webui2]
EOF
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

xml_escape() {
  local value="$1"
  value="${value//&/&amp;}"
  value="${value//</&lt;}"
  value="${value//>/&gt;}"
  print -r -- "$value"
}

render_env_block() {
  local app_kind="$1"
  local service_urls_escaped
  local webui2_urls_escaped
  local aspnet_env_escaped

  service_urls_escaped="$(xml_escape "${TORRENTCORE_SERVICE_URLS}")"
  webui2_urls_escaped="$(xml_escape "${TORRENTCORE_WEBUI2_URLS}")"
  aspnet_env_escaped="$(xml_escape "${TORRENTCORE_ASPNETCORE_ENVIRONMENT}")"

  if [[ "${app_kind}" == "service" ]]; then
    cat <<EOF
        <dict>
            <key>ASPNETCORE_ENVIRONMENT</key>
            <string>${aspnet_env_escaped}</string>
            <key>ASPNETCORE_URLS</key>
            <string>${service_urls_escaped}</string>
        </dict>
EOF
    return
  fi

  cat <<EOF
        <dict>
            <key>ASPNETCORE_ENVIRONMENT</key>
            <string>${aspnet_env_escaped}</string>
            <key>ASPNETCORE_URLS</key>
            <string>${webui2_urls_escaped}</string>
        </dict>
EOF
}

render_plist() {
  local template_path="$1"
  local target_plist="$2"
  local label="$3"
  local program_path="$4"
  local working_directory="$5"
  local stdout_path="$6"
  local stderr_path="$7"
  local app_kind="$8"
  local env_block_file

  env_block_file="$(mktemp)"
  render_env_block "${app_kind}" > "${env_block_file}"

  sed \
    -e "s|__LABEL__|${label}|g" \
    -e "s|__PROGRAM_PATH__|${program_path}|g" \
    -e "s|__WORKING_DIRECTORY__|${working_directory}|g" \
    -e "s|__STDOUT_PATH__|${stdout_path}|g" \
    -e "s|__STDERR_PATH__|${stderr_path}|g" \
    -e "/__ENVIRONMENT_VARIABLES__/{
r ${env_block_file}
d
}" \
    "${template_path}" > "${target_plist}"

  rm -f "${env_block_file}"
}

bootstrap_agent() {
  local target_plist="$1"
  local label="$2"

  launchctl bootout "${LAUNCHD_DOMAIN}" "${target_plist}" 2>/dev/null || true
  launchctl enable "${LAUNCHD_DOMAIN}/${label}"
  launchctl bootstrap "${LAUNCHD_DOMAIN}" "${target_plist}"
  # bootstrap already starts the job (KeepAlive and RunAtLoad). A plain kickstart only starts it when it is not
  # running; kickstart -k here stopped that first start and launched a second copy, which could leave the first
  # one running outside launchd and holding the port.
  launchctl kickstart "${LAUNCHD_DOMAIN}/${label}"
}

url_port() {
  local first_url="${1%%;*}"
  local host_port="${first_url#*://}"
  host_port="${host_port%%/*}"
  local port="${host_port##*:}"
  [[ "${port}" == <-> ]] || return 1
  print -r -- "${port}"
}

agent_pid() {
  local label="$1"
  launchctl print "${LAUNCHD_DOMAIN}/${label}" 2>/dev/null | awk '$1 == "pid" && $2 == "=" { print $3; exit }'
}

# Runs lsof or pgrep; exit code 1 means nothing matched.
process_query() {
  local output
  local query_status=0
  output="$("$@" 2>&1)" || query_status=$?
  if (( query_status > 1 )); then
    tc_log_error "$1 failed (exit ${query_status}): ${output}"
    return 1
  fi
  (( query_status == 0 )) && print -r -- "${output}"
  return 0
}

process_tree_pids() {
  local -a pending=("$1")
  local -a seen=("$1")
  local pid child children
  while (( ${#pending} > 0 )); do
    pid="${pending[1]}"
    pending=("${(@)pending[2,-1]}")
    children="$(process_query pgrep -P "${pid}")" || return 1
    for child in ${(f)children}; do
      if [[ "${child}" == <-> ]] && (( ! ${seen[(Ie)${child}]} )); then
        seen+=("${child}")
        pending+=("${child}")
      fi
    done
  done
  print -r -- "${seen[@]}"
}

# A copy started outside launchd keeps the port, so every later launchd start fails to bind while launchctl still
# shows the job. The port must belong to the launchd-tracked process or its child.
verify_port_owner() {
  local name="$1"
  local label="$2"
  local urls="$3"
  local timeout_seconds=60
  local port tracked_pid listeners holder command_line
  local -a tree foreign

  port="$(url_port "${urls}")" || {
    tc_log_error "${name}: no port found in ${urls}"
    return 1
  }

  local waited=0
  while true; do
    tracked_pid="$(agent_pid "${label}")"
    listeners="$(process_query lsof -nP "-iTCP:${port}" -sTCP:LISTEN -t)" || return 1
    if [[ -n "${tracked_pid}" && -n "${listeners}" ]]; then
      break
    fi
    if (( waited >= timeout_seconds )); then
      if [[ -z "${tracked_pid}" ]]; then
        tc_log_error "${name}: ${label} has no running process after ${timeout_seconds} s; TCP port ${port} was not checked."
      else
        tc_log_error "${name}: nothing is listening on TCP port ${port} after ${timeout_seconds} s (launchd PID ${tracked_pid})."
      fi
      return 1
    fi
    sleep 1
    (( waited += 1 ))
  done

  tree=(${=$(process_tree_pids "${tracked_pid}")}) || return 1
  for holder in ${(f)listeners}; do
    (( ${tree[(Ie)${holder}]} )) || foreign+=("${holder}")
  done
  if (( ${#foreign} > 0 )); then
    for holder in "${foreign[@]}"; do
      command_line="$(ps -o command= -p "${holder}" 2>/dev/null || true)"
      tc_log_error "${name}: TCP port ${port} is held by PID ${holder} (${command_line:-<exited>}), not by the launchd-tracked process ${tracked_pid}."
    done
    tc_log_error "${name}: a copy is running outside launchd; review that process before stopping it."
    return 1
  fi
  print -- "${name}: TCP port ${port} belongs to the launchd-tracked process ${tracked_pid}"
}

retire_legacy_webui_agent() {
  if [[ ! -e "${legacy_webui_target_plist}" ]] && ! launchctl print "${LAUNCHD_DOMAIN}/${legacy_webui_label}" >/dev/null 2>&1; then
    return 0
  fi

  launchctl bootout "${LAUNCHD_DOMAIN}/${legacy_webui_label}" 2>/dev/null || true
  rm -f -- "${legacy_webui_target_plist}"
  print -- "Removed retired ${legacy_webui_label} LaunchAgent"
}

install_managed_bundle() {
  local bundle="$1"
  local installer="${bundle}/Contents/Resources/Deployment/install.zsh"
  if [[ ! -x "${installer}" ]]; then
    tc_log_error "Managed-app installer not found or not executable: ${installer}"
    return 1
  fi
  "${installer}" "${bundle}"
}

target="${1:-all}"
target="$(normalize_target "${target}")" || {
  usage
  exit 1
}

tc_require_file "${SERVICE_TEMPLATE}"
tc_require_file "${WEBUI2_TEMPLATE}"
tc_require_command plutil
tc_require_command lsof
tc_require_command pgrep

mkdir -p "${TARGET_DIR}" "${LOG_DIR}"

if [[ "${target}" == "all" || "${target}" == "service" ]]; then
  if [[ "${service_program_path}" == *.app/Contents/MacOS/* ]]; then
    install_managed_bundle "${service_program_path:h:h:h}"
    verify_port_owner "Service" "${TORRENTCORE_SERVICE_LAUNCH_LABEL}" "${TORRENTCORE_SERVICE_URLS}"
  else
  if [[ ! -x "${service_program_path}" ]]; then
    tc_log_error "TorrentCore.Service executable not found or not executable: ${service_program_path}"
    exit 1
  fi

  render_plist \
    "${SERVICE_TEMPLATE}" \
    "${service_target_plist}" \
    "${TORRENTCORE_SERVICE_LAUNCH_LABEL}" \
    "${service_program_path}" \
    "${service_working_directory}" \
    "${LOG_DIR}/TorrentCore.Service.launchd.out.log" \
    "${LOG_DIR}/TorrentCore.Service.launchd.err.log" \
    "service"

  plutil -lint "${service_target_plist}" >/dev/null
  bootstrap_agent "${service_target_plist}" "${TORRENTCORE_SERVICE_LAUNCH_LABEL}"
  print -- "Installed ${TORRENTCORE_SERVICE_LAUNCH_LABEL}"
  print -- "Service plist: ${service_target_plist}"
  verify_port_owner "Service" "${TORRENTCORE_SERVICE_LAUNCH_LABEL}" "${TORRENTCORE_SERVICE_URLS}"
  fi
fi

if [[ "${target}" == "all" ]]; then
  retire_legacy_webui_agent
fi

if [[ "${target}" == "webui2" || ( "${target}" == "all" && ( -d "${WEBUI2_APP}" || -x "${webui2_program_path}" ) ) ]]; then
  if [[ "${webui2_program_path}" == *.app/Contents/MacOS/* ]]; then
    install_managed_bundle "${WEBUI2_APP}"
    verify_port_owner "WebUI2" "${TORRENTCORE_WEBUI2_LAUNCH_LABEL}" "${TORRENTCORE_WEBUI2_URLS}"
  else
    if [[ ! -x "${webui2_program_path}" ]]; then
      tc_log_error "TorrentCore.WebUI2 executable not found or not executable: ${webui2_program_path}"
      exit 1
    fi

    render_plist \
      "${WEBUI2_TEMPLATE}" \
      "${webui2_target_plist}" \
      "${TORRENTCORE_WEBUI2_LAUNCH_LABEL}" \
      "${webui2_program_path}" \
      "${webui2_working_directory}" \
      "${LOG_DIR}/TorrentCore.WebUI2.launchd.out.log" \
      "${LOG_DIR}/TorrentCore.WebUI2.launchd.err.log" \
      "webui2"

    plutil -lint "${webui2_target_plist}" >/dev/null
    bootstrap_agent "${webui2_target_plist}" "${TORRENTCORE_WEBUI2_LAUNCH_LABEL}"
    print -- "Installed ${TORRENTCORE_WEBUI2_LAUNCH_LABEL}"
    print -- "WebUI2 plist: ${webui2_target_plist}"
    verify_port_owner "WebUI2" "${TORRENTCORE_WEBUI2_LAUNCH_LABEL}" "${TORRENTCORE_WEBUI2_URLS}"
  fi
fi

print -- "Logs: ${LOG_DIR}"
