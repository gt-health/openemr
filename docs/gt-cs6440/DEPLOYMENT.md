# Deploying and maintaining the CS6440 EHR lab

For instructors and TAs. The students' guide is [STUDENT-SETUP.md](STUDENT-SETUP.md).
The GPL, trademark and data rules are in [GPL-COMPLIANCE.md](GPL-COMPLIANCE.md).

## Recommendation

1. **Keep the GT hosted lab as the default**, as the assignment already says,
   but run it on this stack (`docker/gt-local`). It is small enough for a
   constrained server, and it gives hosted and local students the same version,
   data and logins.
2. **Offer local install as an option** for students whose machine passes
   `./manage.sh check`. Students whose machine fails are told, by the script,
   to use the hosted lab.
3. **Publish a prebuilt multi-architecture image** (Apple Silicon/ARM64 and
   Intel/AMD64) with the `GT lab image` workflow; see "Publishing the image"
   below. `manage.sh` downloads it by default (about 330 MB), so neither the
   server nor students build anything. If it isn't available, `manage.sh`
   falls back to building locally.
4. **Retire `docker/development-easy` for students.** It runs six containers
   (including Selenium, CouchDB, LDAP and phpMyAdmin) and installs Composer and
   npm dependencies at first start. In the current student repository (7.0.2) it
   also has a committed GitHub token and README cleanup commands that wipe
   every container and volume on a student's machine.

## Footprint (measured on 8.6.0, Apple Silicon, December 2026)

| | Lab stack (`docker/gt-local`) |
|---|---|
| Containers | 2 (OpenEMR + MariaDB) |
| Image | 1.9 GB on disk, about 330 MB download (compressed) |
| Database after demo load | about 340 MB |
| Memory while idle | OpenEMR about 150 MB, MariaDB about 450-700 MB (the 512 MB buffer pool fills as it's used) |
| Memory limits | OpenEMR 2 GB, MariaDB 1.5 GB |
| First start | about 1-2 minutes with the image present (install, demo data, settings) |
| Later starts | about 15 seconds |
| Building the image instead | about 4 GB Docker memory, about 15 GB free disk, 15-30 minutes |

### Sizing the hosted server

- **Suggested minimum:** 2 vCPU, 4 GB RAM, 10 GB free disk. Pull the published
  image; don't build on the server.
- **Load:** Apache runs PHP in-process, and each busy request costs roughly
  30-60 MB (an estimate; measure under your own load). At the 2 GB limit that
  is about 25-40 requests at the same moment, which is plenty for students
  clicking through the lab at different times.
- **If memory is tighter:**
  - Lower MariaDB's `--innodb-buffer-pool-size` to `256M` in `compose.yaml`.
    The demo database is small.
  - Lower `mem_limit` for both services.

### Running it on the hosted server

1. Clone, then create `.env` from `.env.example` and set:
   - `GT_IMAGE=ghcr.io/gt-health/cs6440-ehr-lab:<version>` (the published image)
   - `GT_PUBLIC_URL=https://coc-cs6440.cc.gatech.edu`
   - `GT_DEMO_LOGIN_PICKER=hosted`, so admin isn't offered
   - `GT_ADMIN_PASS=<a real secret>`, so admin isn't `pass`
2. The stack listens on `127.0.0.1` only. Put the server's existing HTTPS
   front end (Apache or nginx, with the real certificate) in front of
   `https://127.0.0.1:9380`.
3. Run `./manage.sh start`, then `./manage.sh selftest`.
4. **Resets:** the lab has students create a patient in one step and use it in
   later steps. So don't reset nightly while the lab is open. Reset
   (`./manage.sh reset --yes`, which needs no prompt and works from cron)
   before the lab opens, and after it closes, or if the shared data is damaged
   (for example a changed demo portal password).
5. **Credentials:** with this stack, hosted and local both use `Susan2` /
   `susan`. The handout's separate hosted user `Susan2PatientUser` can be
   dropped.

## Maintaining it

**Where to change what.** Each kind of change lives in one place:

| To change | Edit |
|---|---|
| Global settings (portal, APIs, vendor features) | `docker/gt-local/scripts/settings.conf` |
| Which modules are on or off | `KEEP_MODULES` / `OFF_MODULES` in `scripts/configure.sh` |
| Demo accounts in the login dropdowns | `src/Gt/DemoLoginAccounts.php` |
| Hosted URLs, VPN link, minimum machine specs | the block at the top of `manage.sh` |
| Start page and notices | `docker/gt-local/landing/index.html`, and the two picker templates |

**Moving to a new upstream OpenEMR release:**

```bash
git remote add upstream https://github.com/openemr/openemr.git   # once
git fetch upstream --tags
git merge v8_X_Y                      # conflicts, if any, are in the files listed in GPL-COMPLIANCE.md section 6
cd docker/gt-local
./manage.sh build && ./manage.sh reset --yes && ./manage.sh selftest
```

Then walk through the lab and quiz by hand on the new build, because screen
labels can change between releases. Tag the commit (`git tag cs6440-2027spring`)
and push the tag; the workflow publishes the image. Finally, update `GT_IMAGE`
in `.env.example`.

The quiz answer key is not kept in this public repository. Keep the
"labels to recheck" list with the quiz in Canvas.

## Publishing the image

The workflow `.github/workflows/gt-lab-image.yml` builds on **native** GitHub
runners: `ubuntu-24.04` for amd64 and `ubuntu-24.04-arm` for arm64, both free
for public repositories. It then merges the two into one multi-architecture
image. `docker pull` picks the matching one, so the same command works on
every machine in the student guide's table.

1. **Settings > Actions > General:** choose "Allow select actions". Allow
   GitHub- and Docker-authored actions (`actions/*`, `docker/*`), and leave the
   upstream workflows disabled.
2. **Run it:**
   - by hand: Actions > GT lab image > Run workflow, on `gt-sandbox`; or
   - from a tag: `git tag cs6440-2027spring && git push origin cs6440-2027spring`.
3. **Make it public** (first time only): your org's Packages > `cs6440-ehr-lab`
   > Package settings > Change visibility > Public.
4. **Check it:**
   `docker buildx imagetools inspect ghcr.io/gt-health/cs6440-ehr-lab:8.6.0`
   should list both `linux/amd64` and `linux/arm64`.

It produces two tags: `:8.6.0`, which moves to the latest build and is the
one `manage.sh` uses, and `:cs6440-<term>`, which is fixed. Pushing an image
built on a single Mac would be arm64 only, which Intel and AMD machines can't
run. Use the workflow instead.

GPL: each image's labels name its source repository and commit, and that
commit is public here. Keep the tag for as long as the image is offered.

**GitHub Actions on the fork:** keep everything except the lab image off.

- On `gt-sandbox`, the about 85 upstream workflows are moved to
  `.github/workflows-upstream-disabled/`, where GitHub never runs them. The
  only active workflow is `gt-lab-image.yml`, which runs only by hand or on a
  `cs6440-*` tag, never on a push or a schedule.
- After merging upstream, run `ls .github/workflows/`: it should list only
  `gt-lab-image.yml`.
- `master` still holds the upstream workflows. Don't press **Sync fork** on
  GitHub, and don't push `master`, while Actions is enabled: that push would
  register and start them. Merge upstream locally into `gt-sandbox` instead.
  Making `gt-sandbox` the default branch (Settings > General) adds the
  "Run workflow" button for the lab image and shows the course README.
- Actions policy (Settings > Actions > General): "Allow gt-health, and select
  non-gt-health" with `actions/*,docker/*`. Leave SHA pinning off.

## What was verified (December 2026)

- **Lab and quiz:** every quiz step can be completed on 8.6.0, and the answers
  match 7.0.2. One quiz item has a third matching field in both versions (an
  ambiguity that already existed); the instructors have the details.
- **Each `manage.sh` command:**
  - `check`, including the hosted fallback with too little memory
  - `start`, `stop`, `restart` and `status`
  - `log`, `backup`, `configure` and `selftest`
  - `reset`, both prompted and with `--yes`
- **Hosted mode:** admin isn't offered in the picker, `admin`/`pass` is
  refused, and `GT_ADMIN_PASS` works.
- **Patient portal isolation:** each demo patient sees only their own record,
  including when a request names the other patient's id.
- **Upgrade scripts:** after setup they are not reachable over the web, and a
  later schema upgrade in the same container still works. This was an upstream
  bug, fixed in `docker/release/openemr.sh`.
