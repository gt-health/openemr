#!/usr/bin/env bash
# manage.sh - run the GT CS6440 EHR lab (built on OpenEMR) locally.
# License: GPL-3.0 (same as OpenEMR; see LICENSE at the repository root).
#
# Works from any directory on macOS (Apple Silicon or Intel), Linux, and
# Windows through WSL2. Every Docker command goes through `dc`, which is pinned
# to the gt-openemr compose project and this directory, so nothing else on the
# machine is touched.
set -euo pipefail

# ---------------------------------------------------------------------------
# Course settings: update these here each term.
# ---------------------------------------------------------------------------
HOSTED_PROVIDER_URL="https://coc-cs6440.cc.gatech.edu/interface/login/login.php?site=default"
HOSTED_PORTAL_URL="https://coc-cs6440.cc.gatech.edu/portal/"
GT_VPN_URL="https://vpn.gatech.edu/"
# Minimums for running locally. Measured use is ~0.6-1 GB RAM while running;
# building the image locally needs more (webpack, composer).
MIN_CPUS=2
MIN_MEM_MIB_RUN=2800      # Docker memory when using a prebuilt image
MIN_MEM_MIB_BUILD=3600    # Docker memory when building the image here
MIN_DISK_GB_RUN=8
MIN_DISK_GB_BUILD=15
MIN_COMPOSE_VERSION=2.20  # healthcheck start_interval support
# Prebuilt multi-architecture image (amd64 + arm64) published by the
# "GT lab image" workflow. Used unless GT_IMAGE is set or a local build exists.
PUBLISHED_IMAGE="ghcr.io/gt-health/cs6440-ehr-lab:8.6.0"
# ---------------------------------------------------------------------------

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "${DIR}/../.." && pwd)"
PROJECT=gt-openemr
ENV_FILE="${DIR}/.env"
LOCAL_IMAGE="${GT_LOCAL_IMAGE:-cs6440-ehr-lab:local}"

die() { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }

dc() { docker compose -p "${PROJECT}" -f "${DIR}/compose.yaml" --env-file "${ENV_FILE}" "$@"; }

load_env() {
    if [[ ! -f "${ENV_FILE}" ]]; then
        die ".env not found. Run: cp '${DIR}/.env.example' '${ENV_FILE}' and set the passwords."
    fi
    # shellcheck disable=SC1090
    set -a; . "${ENV_FILE}"; set +a
    HTTP_PORT="${GT_HTTP_PORT:-8380}"
    HTTPS_PORT="${GT_HTTPS_PORT:-9380}"
    resolve_image
}

# Which image to run: GT_IMAGE if set; else a local build if one exists
# (maintainers, or an earlier fallback build); else the published image.
resolve_image() {
    if [[ -n "${GT_IMAGE:-}" ]]; then
        IMAGE="${GT_IMAGE}"; IMAGE_CHOSEN=explicit
    elif command -v docker >/dev/null 2>&1 && docker image inspect "${LOCAL_IMAGE}" >/dev/null 2>&1; then
        IMAGE="${LOCAL_IMAGE}"; IMAGE_CHOSEN=local
    else
        IMAGE="${PUBLISHED_IMAGE}"; IMAGE_CHOSEN=published
    fi
    export GT_RUN_IMAGE="${IMAGE}"   # compose.yaml reads this; GT_IMAGE stays the user's choice
}

docker_ready() { command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; }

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

image_present() { docker image inspect "${IMAGE}" >/dev/null 2>&1; }
# A local tag (no registry path) can only be built here, not pulled.
image_is_local_tag() { [[ "${IMAGE}" != */* ]]; }

# ---------------------------------------------------------------------------
# Preflight: is this machine good enough to run the lab locally?
# ---------------------------------------------------------------------------
version_ge() { [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" == "$2" ]]; }

free_disk_gb() { # free space where Docker keeps its data, best effort
    local path="$1" kb
    kb=$(df -Pk "${path}" 2>/dev/null | awk 'NR==2 {print $4}')
    [[ -n "${kb}" ]] && echo $(( kb / 1024 / 1024 )) || echo ""
}

CHECK_RESULT=
CHECK_FAILS=0   # the machine can't run the lab: use the hosted lab
CHECK_FIXES=0   # a setup step is missing: fix it and run again
CHECK_WARNS=0
check_line() { # status label detail
    case "$1" in
        OK) printf '  [ OK ] %-22s %s\n' "$2" "$3" ;;
        WARN) printf '  [WARN] %-22s %s\n' "$2" "$3"; CHECK_WARNS=$((CHECK_WARNS + 1)) ;;
        FIX) printf '  [FIX ] %-22s %s\n' "$2" "$3"; CHECK_FIXES=$((CHECK_FIXES + 1)) ;;
        FAIL) printf '  [FAIL] %-22s %s\n' "$2" "$3"; CHECK_FAILS=$((CHECK_FAILS + 1)) ;;
    esac
}

print_hosted_option() { # [fixable]
    if [[ "${1:-}" == fixable ]]; then
        cat <<EOF

  Fix the [FIX ] items above and run this again. If you can't, complete Lab 1
  with the GT hosted OpenEMR instead, as the assignment describes:
EOF
    else
        cat <<EOF

  This machine can't run the lab locally. Please complete Lab 1 with the
  GT hosted OpenEMR, as the assignment describes (same logins as local):
EOF
    fi
    cat <<EOF

    Provider portal: ${HOSTED_PROVIDER_URL}
    Patient portal:  ${HOSTED_PORTAL_URL}

  Off campus you may need the GT VPN: sign in at ${GT_VPN_URL},
  choose "Enter URL" in the top bar, and paste one of the links above.
EOF
}

run_checks() { # [build]: skip the .env and port checks
    CHECK_FAILS=0; CHECK_FIXES=0; CHECK_WARNS=0
    local context="${1:-}" os arch kernel need_build=0 mem_min disk_min
    os=$(uname -s); arch=$(uname -m); kernel=$(uname -r)
    if [[ -f "${ENV_FILE}" ]]; then load_env; else resolve_image; fi
    echo "Checking whether this machine can run the lab locally..."

    case "${os}" in
        Darwin) check_line OK "Operating system" "macOS ${arch}" ;;
        Linux)
            if grep -qi microsoft /proc/version 2>/dev/null; then
                check_line OK "Operating system" "Windows (WSL2) ${arch}"
            else
                check_line OK "Operating system" "Linux ${arch} (${kernel})"
            fi ;;
        MINGW*|MSYS*|CYGWIN*) check_line FIX "Operating system" "Windows shell detected: run this inside WSL2 (Ubuntu) instead" ;;
        *) check_line FAIL "Operating system" "${os} is not supported" ;;
    esac

    case "${arch}" in
        arm64|aarch64|x86_64|amd64) check_line OK "CPU architecture" "${arch}" ;;
        *) check_line FAIL "CPU architecture" "${arch} is not supported (need Apple Silicon/ARM64 or Intel/AMD64)" ;;
    esac

    if ! command -v docker >/dev/null 2>&1; then
        check_line FIX "Docker" "not installed (install Docker Desktop, or Docker Engine on Linux)"
    elif ! docker info >/dev/null 2>&1; then
        check_line FIX "Docker" "installed but not running: start Docker Desktop"
    else
        check_line OK "Docker" "engine $(docker version --format '{{.Server.Version}}' 2>/dev/null) ($(docker version --format '{{.Server.Arch}}' 2>/dev/null))"
        local cv
        cv=$(docker compose version --short 2>/dev/null | sed 's/^v//')
        if [[ -z "${cv}" ]]; then
            check_line FIX "Docker Compose" "'docker compose' v2 not found: update Docker Desktop"
        elif version_ge "${cv}" "${MIN_COMPOSE_VERSION}"; then
            check_line OK "Docker Compose" "${cv}"
        else
            check_line FIX "Docker Compose" "${cv} is too old (need ${MIN_COMPOSE_VERSION}+): update Docker Desktop"
        fi

        if ! image_present && image_is_local_tag; then need_build=1; fi
        mem_min=$(( need_build ? MIN_MEM_MIB_BUILD : MIN_MEM_MIB_RUN ))
        disk_min=$(( need_build ? MIN_DISK_GB_BUILD : MIN_DISK_GB_RUN ))

        local cpus mem_mib
        cpus=$(docker info --format '{{.NCPU}}' 2>/dev/null || echo 0)
        mem_mib=$(( $(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0) / 1024 / 1024 ))
        if (( cpus >= MIN_CPUS )); then check_line OK "Docker CPUs" "${cpus}"
        else check_line FAIL "Docker CPUs" "${cpus} (need ${MIN_CPUS}+; raise it in Docker Desktop > Settings > Resources)"; fi
        if (( mem_mib >= mem_min )); then check_line OK "Docker memory" "${mem_mib} MiB (need ${mem_min}+)"
        else check_line FAIL "Docker memory" "${mem_mib} MiB (need ${mem_min}+; raise it in Docker Desktop > Settings > Resources)"; fi

        local data_dir free
        if [[ "${os}" == Darwin ]]; then data_dir="${HOME}"; else data_dir=$(docker info --format '{{.DockerRootDir}}' 2>/dev/null || echo /); fi
        [[ -d "${data_dir}" ]] || data_dir=/
        free=$(free_disk_gb "${data_dir}")
        if [[ -z "${free}" ]]; then check_line WARN "Free disk" "could not measure; need about ${disk_min} GB"
        elif (( free >= disk_min )); then check_line OK "Free disk" "${free} GB (need ${disk_min}+)"
        else check_line FAIL "Free disk" "${free} GB (need ${disk_min}+)"; fi

        if (( need_build )); then
            check_line WARN "Image" "not built yet: first start builds it here (about 15-30 min)"
        elif image_present; then
            check_line OK "Image" "${IMAGE} (present)"
        else
            check_line OK "Image" "${IMAGE} (downloaded on first start, about 330 MB)"
        fi
    fi

    if [[ "${context}" == build ]]; then
        :
    elif [[ -f "${ENV_FILE}" ]]; then
        check_line OK ".env" "found"
        local p
        for p in "${HTTP_PORT}" "${HTTPS_PORT}"; do
            if port_in_use "${p}" && ! { docker_ready && our_port "${p}"; }; then
                check_line FIX "Port ${p}" "already in use: change GT_HTTP_PORT/GT_HTTPS_PORT in .env"
            else
                check_line OK "Port ${p}" "free (127.0.0.1 only)"
            fi
        done
    else
        check_line FIX ".env" "missing: cp .env.example .env (then set the passwords)"
    fi

    echo
    if (( CHECK_FAILS > 0 )); then
        echo "Result: this machine does not meet the minimum to run the lab locally."
        CHECK_RESULT=unsupported
        return 1
    fi
    if (( CHECK_FIXES > 0 )); then
        echo "Result: ${CHECK_FIXES} setup step(s) to fix first."
        CHECK_RESULT=fixable
        return 1
    fi
    if (( CHECK_WARNS > 0 )); then
        echo "Result: this machine can run the lab locally (${CHECK_WARNS} note(s) above)."
    else
        echo "Result: this machine can run the lab locally."
    fi
    return 0
}

cmd_check() {
    if ! run_checks; then
        print_hosted_option "${CHECK_RESULT}"
        exit 3
    fi
}

preflight() { # command name
    [[ "${GT_SKIP_CHECK:-0}" == 1 ]] && return 0
    if ! run_checks "$1"; then
        print_hosted_option "${CHECK_RESULT}"
        echo
        echo "  (To try anyway, run: GT_SKIP_CHECK=1 $0 $1)"
        exit 3
    fi
}

# ---------------------------------------------------------------------------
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

  Lab start page:     https://localhost:${HTTPS_PORT}/   (links open provider and portal in new tabs)
  Provider login:     https://localhost:${HTTPS_PORT}/interface/login/login.php?site=default
  Patient portal:     https://localhost:${HTTPS_PORT}/portal/
  FHIR metadata:      https://localhost:${HTTPS_PORT}/apis/default/fhir/metadata
  (Self-signed certificate: accept the browser warning once.)
EOF
}

cmd_build() {
    need_docker
    [[ -n "${IMAGE:-}" ]] || IMAGE="${LOCAL_IMAGE}"
    local sha desc tag="${LOCAL_IMAGE}"
    image_is_local_tag && tag="${IMAGE}"
    sha=$(git -C "${REPO}" rev-parse HEAD 2>/dev/null || echo unknown)
    desc=$(git -C "${REPO}" describe --tags --always --dirty 2>/dev/null || echo unknown)
    info "Building ${tag} for $(docker version --format '{{.Server.Arch}}') from ${REPO} (${desc}, ${sha:0:12})"
    DOCKER_BUILDKIT=1 docker build \
        -f "${DIR}/Dockerfile" -t "${tag}" \
        --build-arg GT_GIT_SHA="${sha}" \
        --build-arg GT_GIT_DESCRIBE="${desc}" \
        --build-arg GT_BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        "${REPO}"
}

# Building needs more than running; check before falling back to a build.
build_resources_ok() {
    local mem_mib free data_dir
    mem_mib=$(( $(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0) / 1024 / 1024 ))
    if [[ "$(uname -s)" == Darwin ]]; then data_dir="${HOME}"; else data_dir=$(docker info --format '{{.DockerRootDir}}' 2>/dev/null || echo /); fi
    [[ -d "${data_dir}" ]] || data_dir=/
    free=$(free_disk_gb "${data_dir}")
    (( mem_mib >= MIN_MEM_MIB_BUILD )) && [[ -n "${free}" ]] && (( free >= MIN_DISK_GB_BUILD ))
}

ensure_image() {
    image_present && return 0
    if ! image_is_local_tag; then
        info "Downloading ${IMAGE} (about 330 MB, first time only)"
        if docker pull --quiet "${IMAGE}"; then
            return 0
        fi
        [[ "${IMAGE_CHOSEN:-}" == explicit ]] && die "could not pull ${IMAGE}. Check GT_IMAGE in .env, or remove it."
        info "The prebuilt image is not available; building it on this machine instead (15-30 min)."
        IMAGE="${LOCAL_IMAGE}"; export GT_RUN_IMAGE="${IMAGE}"
        if [[ "${GT_SKIP_CHECK:-0}" != 1 ]] && ! build_resources_ok; then
            echo "  Building needs ${MIN_MEM_MIB_BUILD} MiB of Docker memory and ${MIN_DISK_GB_BUILD} GB free disk."
            print_hosted_option
            exit 3
        fi
    else
        info "Image ${IMAGE} not found; building it from this checkout."
    fi
    cmd_build
}

cmd_update() {
    need_docker; load_env
    if image_is_local_tag; then
        die "this lab runs a local build (${IMAGE}). Rebuild it with: $0 build && $0 start"
    fi
    info "Downloading the latest ${IMAGE}"
    docker pull "${IMAGE}"
    cmd_start
}

cmd_start() {
    need_docker; load_env; preflight start
    ensure_image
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
    # shellcheck disable=SC2086
    [[ -n "${ids}" ]] && docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}\t{{.MemPerc}}\t{{.CPUPerc}}' ${ids}
    return 0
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
    if [[ "${1:-}" != "--yes" ]]; then
        local answer; read -r -p 'Type "yes" to continue: ' answer
        [[ "${answer}" == yes ]] || { echo "Cancelled."; exit 1; }
    fi
    dc down -v --remove-orphans
    cmd_start
}

cmd_selftest() {
    need_docker; load_env
    [[ "$(health "$(cid openemr)")" == healthy ]] || die "openemr is not running; start it first."
    export PROJECT DIR ENV_FILE HTTPS_PORT
    export -f dc
    bash "${DIR}/scripts/selftest.sh"
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <command>

  check             Check this machine can run the lab (else points to the GT hosted lab)
  start             Check, start, wait until healthy, configure on first run, print URLs
  stop              Stop containers (all data kept)
  restart           Stop, then start
  status            Container health, URLs, OpenEMR version, memory use
  log [openemr|db]  Follow logs (both by default; Ctrl-C to quit)
  build             Rebuild the image from this checkout
  update            Download the latest published image and restart (data kept)
  backup            Save database + sites folder to backups/<timestamp>/
  reset [--yes]     Delete only this project's data and start fresh (asks for "yes")
  configure         Re-apply module and global settings (keeps data)
  selftest          Check logins and patient portal isolation against the running lab

Project: ${PROJECT}   Directory: ${DIR}
EOF
}

case "${1:-}" in
    check) cmd_check ;;
    start) cmd_start ;;
    stop) cmd_stop ;;
    restart) cmd_restart ;;
    status) cmd_status ;;
    log|logs) shift; cmd_log "${1:-}" ;;
    build) preflight build; cmd_build ;;
    update) cmd_update ;;
    backup) cmd_backup ;;
    reset) shift; cmd_reset "${1:-}" ;;
    configure) need_docker; load_env; configure --settings ;;
    selftest) cmd_selftest ;;
    ""|help|-h|--help) usage ;;
    *) echo "Unknown command: $1" >&2; usage; exit 2 ;;
esac
