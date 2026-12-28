# CS6440 EHR lab: Docker setup (built on OpenEMR 8.6.0)

Runs the Georgia Tech CS6440 lab environment: OpenEMR 8.6.0 built **from this
repository**, preloaded with the same synthetic demo data the course has always
used. It runs natively on Apple Silicon/ARM64 and Intel/AMD64: macOS, Windows
through WSL2, or Linux.

> **Sandbox for academic use only.** Not for production or commercial use.
> All data is synthetic. **Do not use or enter PII, PHI or PCI data.**
> Not an official OpenEMR release; see [GPL, trademark and data-use notes](../../docs/gt-cs6440/GPL-COMPLIANCE.md).

- **Students: start with the [student guide](../../docs/gt-cs6440/STUDENT-SETUP.md).**
- Instructors (hosting, sizing, upgrades): [docs/gt-cs6440/DEPLOYMENT.md](../../docs/gt-cs6440/DEPLOYMENT.md)

## Quick start

```bash
cd docker/gt-local
cp .env.example .env     # replace every change-me value
./manage.sh check        # can this machine run it? If not, it points to the GT hosted lab
./manage.sh start        # builds or pulls the image if needed, installs, loads demo data
```

Open **https://localhost:9380/** and accept the self-signed certificate once.

## What runs

- **Compose project:** `gt-openemr`, with only two services: `openemr` and `db`
  (MariaDB 12.3.4).
- **Docker resources:** volumes `gt-openemr-db`, `gt-openemr-sites` and
  `gt-openemr-logs`; network `gt-openemr-net`.
- **Ports:** bound to 127.0.0.1 only: 9380 (HTTPS) and 8380 (HTTP). Change them
  in `.env`.
- **Memory limits:** OpenEMR 2 GB; MariaDB 1.5 GB with
  `innodb_buffer_pool_size=512M`. Measured idle use is about 0.6-0.9 GB in total.
- **Image, chosen in this order:**
  1. `GT_IMAGE`, if set in `.env`.
  2. A local build (`cs6440-ehr-lab:local`), if one exists.
  3. The published multi-architecture image
     `ghcr.io/gt-health/cs6440-ehr-lab:8.6.0` (linux/amd64 + linux/arm64), about
     330 MB to download.

  If that download fails, `start` builds locally (about 1.9 GB on disk; it needs
  about 4 GB of Docker memory and 15 GB of free disk).

## Commands

`manage.sh` works from any directory and only ever touches the `gt-openemr`
project. It is written for the stock macOS `/bin/bash` (3.2) as well as Linux.

| Command | What it does |
|---|---|
| `./manage.sh` | Show help |
| `./manage.sh check` | Check OS, CPU architecture, Docker, Compose, CPUs, memory, disk, `.env` and ports. Exit code 3 (with the hosted-lab links) if the machine can't run it. |
| `./manage.sh start` | Check, then start; wait until healthy; on a fresh install load the demo data and apply settings; print URLs |
| `./manage.sh stop` | Stop the containers. All data is kept. |
| `./manage.sh restart` | Stop, then start |
| `./manage.sh status` | Health, URLs, OpenEMR version, image commit, memory use |
| `./manage.sh log [openemr\|db]` | Follow the logs; both by default. Ctrl-C to quit. |
| `./manage.sh build` | Rebuild the image from this checkout for this machine's architecture |
| `./manage.sh update` | Download the latest published image and restart. Data is kept. |
| `./manage.sh backup` | Save `backups/<timestamp>/openemr.sql.gz` and `sites.tar.gz` (git-ignored) |
| `./manage.sh reset [--yes]` | Delete **only** this project's volumes and reinstall. Asks you to type `yes` unless `--yes` is given (for cron). |
| `./manage.sh configure` | Re-apply settings and modules without touching data |
| `./manage.sh selftest` | Check the start page, API, demo logins and portal isolation against the running lab |

`GT_SKIP_CHECK=1 ./manage.sh start` skips the preflight check, which can help
on unusual machines. After changing application code, run
`./manage.sh build && ./manage.sh start`; that keeps the data.

## Configuration (`.env`)

| Variable | Default | Meaning |
|---|---|---|
| `MYSQL_ROOT_PASS`, `MYSQL_PASS`, `OE_PASS` | (required) | Local database and install passwords |
| `GT_HTTP_PORT`, `GT_HTTPS_PORT` | 8380, 9380 | Host ports (127.0.0.1 only) |
| `GT_IMAGE` | (unset) | Pin an image. Unset: a local build if present, else the published image. |
| `GT_DEMO_LOGIN_PICKER` | `local` | Login-page demo dropdown: `local` (with admin), `hosted` (without admin), `0` (off: upstream pages) |
| `GT_PUBLIC_URL` | `https://localhost:<GT_HTTPS_PORT>` | Hosted: the public address, used for the portal and OAuth links |
| `GT_ADMIN_PASS` | (empty) | Hosted: replaces the demo admin password `pass` |

## Demo accounts (synthetic, from the lab handout)

| Provider login | Password | Portal login | Password | Email |
|---|---|---|---|---|
| admin (local only) | pass (type it) | Phil1 | phil | heya@invalid.email.com |
| physician | physician | Susan2 | susan | nana@invalid.email.com |
| clinician | clinician | | | |
| accountant | accountant | | | |
| receptionist | receptionist | | | |

## What the setup configures

`scripts/configure.sh` runs on the first start after an install or reset. It:

1. Loads OpenEMR's public demo data (`demo_5_0_0_5.sql`, pinned by checksum),
   the same data as `openemr-cmd drid`, and upgrades it with `sql_upgrade.php`.
2. Applies [`scripts/settings.conf`](scripts/settings.conf):
   - **On:** patient portal, REST and FHIR APIs, clinical rules, CQM.
   - **Off:** outgoing email, fax/SMS, payment processing, e-prescribing, Direct
     messaging, clearinghouse, Google/LDAP sign-in, telemetry.
3. Uses OpenEMR's module manager (`bin/console openemr:zfc-module`):
   - **Keeps on:** Immunization, Documents, Ccr, Carecoordination,
     Syndromicsurveillance.
   - **Registers as disabled:** the modules that need an outside vendor
     account, plus prior-authorizations, ehi-exporter and dashboard-context.

No code is deleted. **Email is off**, so portal password reset,
self-registration, emailed portal logins and email notifications don't work;
in-app portal messaging does.

## Differences from the upstream release image (`docker/release`)

| Difference | Why |
|---|---|
| Source is copied from this checkout instead of `git clone` | Run exactly what's in the repo |
| `docker/` and the export-ignored dev folders (tests, CI, tools) are not in the web root | Upstream serves `docker/`, including its dev TLS private keys |
| Permissions are set in a separate build stage and the app is copied once | Upstream stores the app twice (3.7 GB vs 1.9 GB) |
| The asset build is pinned to 2 CPUs | Fits a 4 GB Docker VM |
| A course start page at `/gt-lab/` (and `/` redirects there) | Links to both logins, with the academic-use notice |
| Apache adds `landing/demo-picker.js` to the two login pages | Demo account dropdown and notice without changing any OpenEMR file |

## Known limits

- **The portal payment page is still reachable.** `/portal/portal_payment.php`
  shows card-number fields by direct URL even though online payments are off.
  This is upstream behaviour. Never enter a card number.
- **C-CDA generation is off.** It needs a separate Node service that isn't
  included.
- **Disabled modules' PHP files are still requestable without a login.** None
  return patient data.
