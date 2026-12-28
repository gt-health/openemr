#!/usr/bin/env bash
# upstream-merge.sh - bring upstream OpenEMR fixes into the course branch.
# License: GPL-3.0 (same as OpenEMR; see LICENSE at the repository root).
#
# Usage (from anywhere, on a clean gt-sandbox checkout):
#   docker/gt-local/scripts/upstream-merge.sh upstream/rel-860   # 8.6.x maintenance fixes
#   docker/gt-local/scripts/upstream-merge.sh v8_6_1             # a patch release tag
#
# It merges locally (never use GitHub's "Sync fork"), keeps every upstream
# workflow out of .github/workflows/, and prints the test steps. It does not
# push; review, test, then `git push origin gt-sandbox` yourself.
# Written for the stock macOS bash 3.2.
set -euo pipefail

REF="${1:-}"
BRANCH=gt-sandbox
UPSTREAM_URL=https://github.com/openemr/openemr.git
KEEP_WORKFLOW=gt-lab-image.yml
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${REPO}"

die() { echo "ERROR: $*" >&2; exit 1; }

[[ -n "${REF}" ]] || die "usage: $0 <upstream ref>   e.g. upstream/rel-860 or v8_6_1"
[[ "$(git rev-parse --abbrev-ref HEAD)" == "${BRANCH}" ]] || die "check out ${BRANCH} first"
[[ -z "$(git status --porcelain)" ]] || die "working tree is not clean; commit or stash first"
case "${REF}" in
    master|upstream/master|origin/master)
        die "don't merge upstream master (next-version development). Use upstream/rel-860 or a v8_6_* tag." ;;
esac

git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "${UPSTREAM_URL}"
echo "==> Fetching upstream"
git fetch upstream --tags --quiet
git rev-parse --verify --quiet "${REF}^{commit}" >/dev/null || die "unknown ref: ${REF}"

before_db=$(sed -n "s/^\$v_database = \([0-9]*\);/\1/p" version.php)
count=$(git rev-list --count "HEAD..${REF}")
echo "==> Merging ${REF} (${count} new upstream commits) into ${BRANCH}"
if ! git merge --no-ff --no-edit -m "chore(upstream): merge ${REF} into ${BRANCH}" "${REF}"; then
    cat <<EOF

Merge conflicts. The course changes only one OpenEMR file, docker/release/openemr.sh
(marked "GT CS6440"); everything else lives in our own folders. If upstream
fixed the same thing, take upstream's version. Workflow files under
.github/ may also conflict: keep them in .github/workflows-upstream-disabled/.
Then: git add <files> && git commit, and run this script's checks by hand:
  ls .github/workflows/      # must list only ${KEEP_WORKFLOW}
EOF
    exit 1
fi

# Any workflow upstream added or brought back must stay inactive.
moved=0
for f in .github/workflows/*; do
    [[ -e "$f" ]] || continue
    [[ "$(basename "$f")" == "${KEEP_WORKFLOW}" ]] && continue
    git mv -f "$f" .github/workflows-upstream-disabled/
    moved=$((moved + 1))
done
if (( moved > 0 )); then
    git commit -q -m "ci(gt-lab): keep ${moved} new upstream workflow(s) inactive"
    echo "==> Moved ${moved} upstream workflow(s) to .github/workflows-upstream-disabled/"
fi
echo "==> .github/workflows/ now holds: $(ls .github/workflows/ | tr '\n' ' ')"

after_db=$(sed -n "s/^\$v_database = \([0-9]*\);/\1/p" version.php)
echo "==> Version: $(sed -nE "s/^\$v_(major|minor|patch) = '([0-9]+)';/\2/p" version.php | paste -sd. -), database revision ${before_db} -> ${after_db}"

cat <<EOF

Next steps:
  cd docker/gt-local
  ./manage.sh build && ./manage.sh reset --yes && ./manage.sh selftest
  # walk through the lab and quiz by hand; screen labels can change
  git push origin ${BRANCH}
  # publish: Actions > GT lab image > Run workflow (or push a cs6440-* tag)
EOF
