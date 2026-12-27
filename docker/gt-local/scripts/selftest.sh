#!/usr/bin/env bash
# selftest.sh - smoke test for the running gt-openemr lab. Run via:
#   ./manage.sh selftest
# License: GPL-3.0 (same as OpenEMR; see LICENSE at the repository root).
#
# Checks: start page, provider logins for the demo roles, patient portal login
# for both demo patients, and that each patient sees only their own record,
# including when a request names the other patient's id.
#
# Patient markers (last name, problems, medications, allergies) are read from
# the database at run time, so no lab answers are written in this file.
set -uo pipefail

: "${HTTPS_PORT:?}"
BASE="https://localhost:${HTTPS_PORT}"
WORK=$(mktemp -d)
trap 'rm -rf "${WORK}"' EXIT
FAILS=0

pass() { printf '  PASS  %s\n' "$*"; }
fail() { printf '  FAIL  %s\n' "$*"; FAILS=$((FAILS + 1)); }

sql() { # query -> tab-separated rows
    dc exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb -u root -N -B openemr' <<<"$1"
}

echo "Start page and API"
code=$(curl -sk -o /dev/null -w '%{http_code} %{redirect_url}' "${BASE}/")
[[ "${code}" == "302 ${BASE}/gt-lab/" ]] && pass "/ redirects to /gt-lab/" || fail "/ -> ${code}"
curl -sk "${BASE}/gt-lab/" | grep -q 'disclaimer-dialog' && pass "start page shows the academic-use notice" || fail "start page notice missing"
code=$(curl -sk -o /dev/null -w '%{http_code}' "${BASE}/apis/default/fhir/metadata")
[[ "${code}" == 200 ]] && pass "FHIR metadata (HTTP 200)" || fail "FHIR metadata HTTP ${code}"
code=$(curl -sk -o /dev/null -w '%{http_code}' "${BASE}/apis/default/fhir/Patient")
[[ "${code}" == 401 ]] && pass "FHIR Patient without a token is refused (HTTP 401)" || fail "FHIR Patient without token HTTP ${code}"

echo "Provider logins"
provider_login() { # user pass -> 0 if the main app loads
    local jar="${WORK}/$1.jar" final
    curl -sk -c "${jar}" -b "${jar}" -o /dev/null "${BASE}/interface/login/login.php?site=default"
    final=$(curl -sk -c "${jar}" -b "${jar}" -L -o /dev/null -w '%{url_effective}' \
        --data-urlencode "authUser=$1" --data-urlencode "clearPass=$2" \
        -d new_login_session_management=1 -d languageChoice=1 \
        "${BASE}/interface/main/main_screen.php?auth=login&site=default")
    [[ "${final}" == *"/interface/main/tabs/main.php"* ]]
}
for u in physician clinician accountant receptionist; do
    provider_login "$u" "$u" && pass "login as $u" || fail "login as $u"
done
if [[ -z "${GT_ADMIN_PASS:-}" ]]; then
    provider_login admin pass && pass "login as admin (local demo password)" || fail "login as admin"
fi
provider_login physician wrong-password && fail "wrong password was accepted" || pass "wrong password is refused"

echo "Patient portal"
# Written for bash 3.2 (macOS /bin/bash): no associative arrays.
patient_pid() { sql "SELECT pid FROM patient_access_onsite WHERE portal_username = '$1'"; }
patient_email() { sql "SELECT p.email FROM patient_data p WHERE p.pid = $1"; }
patient_markers() { # distinctive values for one patient, as an ERE alternation
    sql "SELECT lname FROM patient_data WHERE pid = $1
        UNION SELECT DISTINCT title FROM lists WHERE pid = $1
          AND type IN ('medical_problem','medication','allergy')
          AND title NOT IN (SELECT title FROM lists WHERE pid <> $1)" | paste -sd'|' -
}

portal_check() { # user password other_user
    local user="$1" password="$2" other="$3" pid opid email own theirs jar where page code
    local leaks=0 seen_own=0
    pid=$(patient_pid "${user}"); opid=$(patient_pid "${other}")
    if [[ -z "${pid}" || -z "${opid}" ]]; then fail "${user}/${other}: demo portal patients missing"; return; fi
    email=$(patient_email "${pid}")
    own=$(patient_markers "${pid}"); theirs=$(patient_markers "${opid}")
    jar="${WORK}/${user}.portal"
    curl -sk -c "${jar}" -b "${jar}" -o /dev/null "${BASE}/portal/index.php?site=default"
    where=$(curl -sk -c "${jar}" -b "${jar}" -o /dev/null -w '%{redirect_url}' \
        --data-urlencode "uname=${user}" --data-urlencode "pass=${password}" \
        --data-urlencode "passaddon=${email}" -d languageChoice=1 "${BASE}/portal/get_patient_info.php")
    if [[ "${where}" != *"/portal/home.php" ]]; then fail "${user}: portal login (${where})"; return; fi
    pass "${user}: portal login"

    for page in home.php get_profile.php get_medications.php get_problems.php get_allergies.php \
                get_prescriptions.php get_lab_results.php get_patient_documents.php \
                messaging/messages.php report/portal_patient_report.php report/pat_ledger.php \
                "get_profile.php?pid=${opid}" "get_medications.php?pid=${opid}" \
                "report/portal_patient_report.php?pid=${opid}"; do
        curl -sk -b "${jar}" -c "${jar}" -o "${WORK}/page" "${BASE}/portal/${page}"
        grep -qiE "${own}" "${WORK}/page" && seen_own=$((seen_own + 1))
        if grep -qiE "${theirs}" "${WORK}/page"; then
            leaks=$((leaks + 1)); fail "${user}: ${page} shows ${other}'s data"
        fi
    done
    if (( seen_own > 0 )); then pass "${user}: own record visible on ${seen_own} pages"; else fail "${user}: own record not visible"; fi
    if (( leaks == 0 )); then pass "${user}: none of ${other}'s data on any page, including pid=${opid} requests"; fi
    curl -sk -b "${jar}" -c "${jar}" -o /dev/null "${BASE}/portal/logout.php"
    code=$(curl -sk -b "${jar}" -o /dev/null -w '%{http_code}' "${BASE}/portal/home.php")
    if [[ "${code}" == 302 ]]; then pass "${user}: logged out (home.php redirects)"; else fail "${user}: after logout home.php HTTP ${code}"; fi
}
portal_check Phil1 phil Susan2
portal_check Susan2 susan Phil1

echo
if (( FAILS > 0 )); then
    echo "selftest: ${FAILS} check(s) FAILED"
    exit 1
fi
echo "selftest: all checks passed"
