#!/usr/bin/env bash
# manage.sh - start/stop/inspect the GT CS6440 local OpenEMR (project gt-openemr).
# Works from any directory on macOS and Linux. Every Docker command goes
# through `dc`, which is pinned to project gt-openemr and this directory.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "${DIR}/../.." && pwd)"
PROJECT=gt-openemr
IMAGE=gt-openemr:local
ENV_FILE="${DIR}/.env"

die() { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }

dc() { docker compose -p "${PROJECT}" -f "${DIR}/compose.yaml" --env-file "${ENV_FILE}" "$@"; }

load_env() {
    [[ -f "${ENV_FILE}" ]] || die ".env not found. Run: cp '${DIR}/.env.example' '${ENV_FILE}' and set the passwords."
    # shellcheck disable=SC1090
    set -a; . "${ENV_FILE}"; set +a
    HTTP_PORT="${GT_HTTP_PORT:-8380}"
    HTTPS_PORT="${GT_HTTPS_PORT:-9380}"
}

need_docker() {
    command -v docker >/dev/null 2>&1 || die "docker is not installed or not on PATH."
    docker info >/dev/null 2>&1 || die "Docker is not running. Start Docker Desktop (or the docker service) and retry."
    docker compose version >/dev/null 2>&1 || die "'docker compose' (v2) is required."
}

port_in_use() {
    local p="$1"
    if command -v lsof >/dev/null 2>&1; then
        lsof -nP -iTCP:"${p}" -sTCP:LISTEN >/dev/null 2>&1 && return 0
    elif command -v ss >/dev/null 2>&1; then
        ss -ltn "sport = :${p}" 2>/dev/null | grep -q LISTEN && return 0
    elif command -v nc >/dev/null 2>&1; then
        nc -z 127.0.0.1 "${p}" >/dev/null 2>&1 && return 0
    fi
    return 1
}

# Our own containers already holding the ports is fine.
our_port() { dc ps --status running --format '{{.Ports}}' 2>/dev/null | grep -q "127.0.0.1:$1->"; }

check_ports() {
    local p
    for p in "${HTTP_PORT}" "${HTTPS_PORT}"; do
        if port_in_use "${p}" && ! our_port "${p}"; then
            die "port ${p} is already in use by something else. Change GT_HTTP_PORT/GT_HTTPS_PORT in .env."
        fi
    done
}

health() { docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$1" 2>/dev/null || echo missing; }
cid() { dc ps -q "$1" 2>/dev/null; }

wait_healthy() {
    local timeout="${1:-900}" start s_db s_oe
    start=$(date +%s)
    info "Waiting for containers to become healthy (first install can take several minutes)..."
    while :; do
        s_db=$(health "$(cid db)"); s_oe=$(health "$(cid openemr)")
        printf '    db=%-10s openemr=%-10s (%ss)\n' "${s_db}" "${s_oe}" "$(( $(date +%s) - start ))"
        [[ "${s_db}" == healthy && "${s_oe}" == healthy ]] && return 0
        [[ "${s_oe}" == unhealthy || "${s_oe}" == exited ]] && { dc logs --tail 40 openemr; die "openemr is ${s_oe}."; }
        (( $(date +%s) - start > timeout )) && die "timed out after ${timeout}s; see: $0 log"
        sleep 10
    done
}

configure() { dc exec -T openemr bash /gt-scripts/configure.sh "$@"; }

print_urls() {
    cat <<EOF

  OpenEMR (provider): https://localhost:${HTTPS_PORT}/interface/login/login.php?site=default
  Patient portal:     https://localhost:${HTTPS_PORT}/portal/
  FHIR metadata:      https://localhost:${HTTPS_PORT}/apis/default/fhir/metadata
  Plain HTTP:         http://localhost:${HTTP_PORT}/
  (Self-signed certificate: accept the browser warning once.)
EOF
}

cmd_build() {
    need_docker
    local sha desc
    sha=$(git -C "${REPO}" rev-parse HEAD 2>/dev/null || echo unknown)
    desc=$(git -C "${REPO}" describe --tags --always --dirty 2>/dev/null || echo unknown)
    info "Building ${IMAGE} from ${REPO} (${desc}, ${sha:0:12})"
    DOCKER_BUILDKIT=1 docker build \
        -f "${DIR}/Dockerfile" -t "${IMAGE}" \
        --build-arg GT_GIT_SHA="${sha}" \
        --build-arg GT_GIT_DESCRIBE="${desc}" \
        --build-arg GT_BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        "${REPO}"
}

cmd_start() {
    need_docker; load_env; check_ports
    docker image inspect "${IMAGE}" >/dev/null 2>&1 || { info "Image ${IMAGE} not found; building it first."; cmd_build; }
    info "Starting project ${PROJECT}"
    dc up -d --quiet-pull
    wait_healthy
    configure
    print_urls
}

cmd_stop() { need_docker; load_env; info "Stopping ${PROJECT} (data is kept)"; dc stop; }

cmd_restart() { cmd_stop; cmd_start; }

cmd_status() {
    need_docker; load_env
    dc ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
    local oe; oe=$(cid openemr)
    if [[ -n "${oe}" && "$(health "${oe}")" == healthy ]]; then
        printf '\nOpenEMR version: '
        dc exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb -u root -N -B openemr -e "SELECT CONCAT(v_major,\".\",v_minor,\".\",v_patch,v_tag,\" (database \",v_database,\")\") FROM version"'
        printf 'Image source:    '; dc exec -T openemr sh -c 'tr "\n" " " < /etc/gt-build-info'; echo
        print_urls
    fi
    echo
    local ids; ids=$(dc ps -q)
    [[ -n "${ids}" ]] && docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}\t{{.MemPerc}}\t{{.CPUPerc}}' ${ids}
}

cmd_log() {
    need_docker; load_env
    case "${1:-}" in
        "") dc logs -f --tail 100 ;;
        openemr) dc logs -f --tail 100 openemr ;;
        db) dc logs -f --tail 100 db ;;
        *) die "usage: $0 log [openemr|db]" ;;
    esac
}

cmd_backup() {
    need_docker; load_env
    [[ "$(health "$(cid db)")" == healthy ]] || die "db is not running; start it first."
    local out; out="${DIR}/backups/$(date +%Y%m%d-%H%M%S)"
    mkdir -p "${out}"
    info "Dumping database to ${out}/openemr.sql.gz"
    dc exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb-dump -u root --single-transaction --routines --triggers openemr' | gzip > "${out}/openemr.sql.gz"
    info "Archiving sites folder to ${out}/sites.tar.gz"
    dc exec -T openemr tar -C /var/www/localhost/htdocs/openemr -czf - sites > "${out}/sites.tar.gz"
    ls -lh "${out}"
}

cmd_reset() {
    need_docker; load_env
    echo "This deletes ALL data of project ${PROJECT} (volumes gt-openemr-db, gt-openemr-sites, gt-openemr-logs)"
    echo "and reinstalls from scratch. Nothing outside ${PROJECT} is touched."
    local answer; read -r -p 'Type "yes" to continue: ' answer
    [[ "${answer}" == yes ]] || { echo "Cancelled."; exit 1; }
    dc down -v --remove-orphans
    cmd_start
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <command>

  start             Check Docker/.env/ports, start, wait until healthy, print URLs
  stop              Stop containers (all data kept)
  restart           Stop, then start
  status            Container health, URLs, OpenEMR version, memory use
  log [openemr|db]  Follow logs (both by default)
  build             Rebuild the image from this checkout
  backup            Save database + sites folder to backups/<timestamp>/
  reset             Delete only this project's data and start fresh (asks for "yes")
  configure         Re-apply module and global settings (keeps data)

Project: ${PROJECT}   Directory: ${DIR}
EOF
}

case "${1:-}" in
    start) cmd_start ;;
    stop) cmd_stop ;;
    restart) cmd_restart ;;
    status) cmd_status ;;
    log|logs) shift; cmd_log "${1:-}" ;;
    build) cmd_build ;;
    backup) cmd_backup ;;
    reset) cmd_reset ;;
    configure) need_docker; load_env; configure --settings ;;
    ""|help|-h|--help) usage ;;
    *) echo "Unknown command: $1" >&2; usage; exit 2 ;;
esac
