#!/usr/bin/env bash
# Runs INSIDE the gt-openemr openemr container (manage.sh calls it).
# License: GPL-3.0 (same as OpenEMR; see LICENSE at the repository root).
#
#   configure.sh            first run after an install/reset: load the course
#                           demo data, then apply settings and modules.
#                           Later runs do nothing (marker file present).
#   configure.sh --settings re-apply settings and modules only (keeps data).
#
# Settings live in settings.conf. Modules are changed through OpenEMR's own
# module manager CLI (bin/console openemr:zfc-module). No code is changed.
set -euo pipefail

OE=/var/www/localhost/htdocs/openemr
MARKER="${OE}/sites/default/.gt-configured"
HERE=/gt-scripts
MODE="${1:-auto}"
DB_NAME=openemr

: "${MYSQL_HOST:?}" "${MYSQL_ROOT_PASS:?}" "${GT_PUBLIC_URL:?}"
export MYSQL_PWD="${MYSQL_ROOT_PASS}"
sql() { mariadb --skip-ssl -h "${MYSQL_HOST}" -u root -N -B "${DB_NAME}" "$@"; }
as_apache() { su-exec apache "$@"; }
console() { (cd "${OE}" && as_apache php bin/console "$@"); }

# Laminas modules students use: keep enabled.
KEEP_MODULES=(Immunization Documents Ccr Carecoordination Syndromicsurveillance)
# Modules that need an outside vendor account, or are not needed: disabled.
OFF_MODULES=(
    oe-module-faxsms oe-module-comlink-telehealth oe-module-weno oe-module-dorn
    oe-module-claimrev-connect oe-module-prior-authorizations
    oe-module-ehi-exporter oe-module-dashboard-context
)

load_demo_data() {
    echo "== Loading course demo data (demo_5_0_0_5.sql, same as 'openemr-cmd drid')"
    mariadb-dump --skip-ssl -h "${MYSQL_HOST}" -u root --add-drop-table --no-data "${DB_NAME}" \
        | grep '^DROP' \
        | { echo 'SET FOREIGN_KEY_CHECKS=0;'; cat; echo 'SET FOREIGN_KEY_CHECKS=1;'; } \
        | sql
    sql < /root/demo_5_0_0_5.sql
    echo "== Upgrading demo data from 5.0.0 to this checkout's schema (sql_upgrade.php)"
    # After setup, openemr.sh moves the upgrade scripts (which run without
    # authentication) out of the web root to /root/openemr-upgrade-scripts.
    # Put them back only while the upgrade runs.
    local f staged=()
    for f in sql_upgrade.php acl_upgrade.php sql_patch.php; do
        if [[ ! -e "${OE}/${f}" ]]; then
            install -m 0444 -o apache -g apache "/root/openemr-upgrade-scripts/${f}" "${OE}/${f}"
            staged+=("${OE}/${f}")
        fi
    done
    # shellcheck disable=SC2064
    trap "rm -f ${staged[*]}" EXIT
    if ! (cd "${OE}" && as_apache php -f sql_upgrade.php -- --from=5.0.0) > /var/log/gt-sql-upgrade.log 2>&1 \
        || grep -q 'CRITICAL: Uncaught' /var/log/gt-sql-upgrade.log; then
        echo "sql_upgrade failed; see /var/log/gt-sql-upgrade.log" >&2
        grep -E 'CRITICAL|ERROR|Fatal' /var/log/gt-sql-upgrade.log | head -10 >&2
        exit 1
    fi
    rm -f "${staged[@]}"
    trap - EXIT
    tail -3 /var/log/gt-sql-upgrade.log
    echo "== Converting tables to utf8mb4_general_ci"
    sql -e "SELECT CONCAT('ALTER TABLE \`', TABLE_NAME, '\` CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;')
            FROM information_schema.TABLES WHERE TABLE_SCHEMA='${DB_NAME}' AND TABLE_TYPE='BASE TABLE'" | sql
    sql -e "ALTER DATABASE \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci"
}

apply_settings() {
    echo "== Applying global settings from settings.conf"
    local name value count=0
    while IFS='|' read -r name value || [[ -n "${name}" ]]; do
        [[ -z "${name}" || "${name}" == \#* ]] && continue
        value="${value//\$\{GT_PUBLIC_URL\}/${GT_PUBLIC_URL}}"
        value="${value//\'/\'\'}"
        sql -e "INSERT INTO globals (gl_name, gl_index, gl_value) VALUES ('${name}', 0, '${value}')
                ON DUPLICATE KEY UPDATE gl_value = VALUES(gl_value)"
        count=$((count + 1))
    done < "${HERE}/settings.conf"
    echo "   ${count} settings applied"

    echo "== Background services: outgoing email and vendor services off"
    sql -e "UPDATE background_services SET active = 0 WHERE name IN ('Email_Service','phimail','MedEx','X12_SFTP','X12_SFTP_Receive')"

    echo "== Telemetry and product registration: opted out"
    local ver
    ver=$(sql -e "SELECT CONCAT(v_major,'.',v_minor,'.',v_patch,v_tag,IF(v_realpatch>0,CONCAT('.',v_realpatch),'')) FROM version LIMIT 1")
    sql -e "DELETE FROM product_registration;
            INSERT INTO product_registration (email, opt_out, telemetry_disabled, last_ask_date, last_ask_version)
            VALUES (NULL, 1, 1, NOW(), '${ver}')"
}

# Hosted deployments: the demo data sets admin's password to "pass" (the lab
# handout's local-only credential). If GT_ADMIN_PASS is set, replace it.
set_admin_password() {
    [[ -n "${GT_ADMIN_PASS:-}" ]] || return 0
    echo "== Setting admin password from GT_ADMIN_PASS"
    local hash
    hash=$(php -r 'echo password_hash((string) getenv("GT_ADMIN_PASS"), PASSWORD_DEFAULT);')
    sql -e "UPDATE users_secure SET password = '${hash}', last_update_password = NOW() WHERE username = 'admin'"
}

apply_modules() {
    echo "== Modules (OpenEMR module manager CLI)"
    console openemr:zfc-module --modaction=discover
    local m
    for m in "${KEEP_MODULES[@]}"; do
        console openemr:zfc-module --modname="${m}" --modaction=enable >/dev/null
    done
    for m in "${OFF_MODULES[@]}"; do
        console openemr:zfc-module --modname="${m}" --modaction=disable >/dev/null 2>&1 \
            || echo "   (${m} not present on disk; nothing to disable)"
    done
    console openemr:zfc-module --modaction=list
}

case "${MODE}" in
    auto)
        if [[ -f "${MARKER}" ]]; then
            echo "Already configured ($(cat "${MARKER}")). Use 'manage.sh configure' to re-apply settings."
            exit 0
        fi
        load_demo_data
        apply_settings
        set_admin_password
        apply_modules
        ;;
    --settings)
        apply_settings
        set_admin_password
        apply_modules
        ;;
    *)
        echo "usage: configure.sh [--settings]" >&2
        exit 2
        ;;
esac

date -u +%Y-%m-%dT%H:%M:%SZ > "${MARKER}"
chown apache:apache "${MARKER}"
echo "== Configuration complete"
