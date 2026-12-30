#!/usr/bin/env bash
# Shared helper functions and paths for scripts in bin/.

if [[ -z "${_TRAEFIK_COMMON_LOADED:-}" ]]; then
  _TRAEFIK_COMMON_LOADED=1

  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
  COMPOSE_FILE="$PROJECT_ROOT/docker-compose.yml"
  ENV_FILE="${TRAEFIK_ENV_FILE:-$PROJECT_ROOT/.env}"
  ACME_FILE="${TRAEFIK_ACME_FILE:-$PROJECT_ROOT/acme.json}"

  if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    _COLOR_RESET=$'\033[0m'
    _COLOR_BLUE=$'\033[0;34m'
    _COLOR_GREEN=$'\033[0;32m'
    _COLOR_YELLOW=$'\033[0;33m'
    _COLOR_RED=$'\033[0;31m'
  else
    _COLOR_RESET=""
    _COLOR_BLUE=""
    _COLOR_GREEN=""
    _COLOR_YELLOW=""
    _COLOR_RED=""
  fi

  log_info() {
    printf '%s[INFO]%s %s\n' "$_COLOR_BLUE" "$_COLOR_RESET" "$*"
  }

  log_ok() {
    printf '%s[OK]%s %s\n' "$_COLOR_GREEN" "$_COLOR_RESET" "$*"
  }

  log_warn() {
    printf '%s[WARN]%s %s\n' "$_COLOR_YELLOW" "$_COLOR_RESET" "$*" >&2
  }

  log_error() {
    printf '%s[ERROR]%s %s\n' "$_COLOR_RED" "$_COLOR_RESET" "$*" >&2
  }

  die() {
    log_error "$*"
    exit 1
  }

  get_file_mode() {
    local file="$1"
    if stat -c '%a' "$file" >/dev/null 2>&1; then
      stat -c '%a' "$file"
    elif stat -f '%Lp' "$file" >/dev/null 2>&1; then
      stat -f '%Lp' "$file"
    else
      printf ''
    fi
  }

  require_docker_compose() {
    if ! command -v docker >/dev/null 2>&1; then
      die "Docker is not installed or not in PATH. Install Docker first: https://docs.docker.com/get-docker/"
    fi
    if ! docker compose version >/dev/null 2>&1; then
      die "Docker Compose plugin ('docker compose') is not available."
    fi
  }

  is_docker_daemon_running() {
    docker info >/dev/null 2>&1
  }

  require_env_file() {
    if [[ ! -f "$ENV_FILE" ]]; then
      die "Missing environment file: $ENV_FILE. Run './bin/setup' first."
    fi
  }

  ensure_acme_file() {
    local acme_path="${1:-$ACME_FILE}"
    local acme_dir current_mode

    acme_dir="$(dirname "$acme_path")"
    if [[ ! -d "$acme_dir" ]]; then
      mkdir -p "$acme_dir"
    fi

    if [[ -d "$acme_path" ]]; then
      if [[ -z "$(ls -A "$acme_path" 2>/dev/null)" ]]; then
        log_warn "$acme_path is an empty directory (likely created by Docker before setup). Replacing it with a file."
        rmdir "$acme_path"
      else
        die "$acme_path is a non-empty directory. Remove or move it manually before starting Traefik."
      fi
    fi

    if [[ ! -f "$acme_path" ]]; then
      (
        umask 077
        : > "$acme_path"
      )
      chmod 600 "$acme_path"
      log_ok "Created $acme_path with permissions 600."
    else
      current_mode="$(get_file_mode "$acme_path")"
      if [[ "$current_mode" != "600" ]]; then
        chmod 600 "$acme_path"
        log_ok "Updated permissions on $acme_path from ${current_mode:-unknown} to 600."
      else
        log_ok "ACME storage file ready: $acme_path (mode 600)."
      fi
    fi
  }

  run_compose() {
    if [[ -f "$ENV_FILE" ]]; then
      docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" "$@"
    else
      docker compose -f "$COMPOSE_FILE" "$@"
    fi
  }
fi
