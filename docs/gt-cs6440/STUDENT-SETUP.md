# Lab 1: running the EHR lab on your own computer

*Suggested replacement for the "Deploying OpenEMR via Docker" section of the
Lab 1 page. The hosted option stays the recommended path.*

> **Sandbox for academic use only.** Not for production or commercial use.
> Everything in it is synthetic. Do not enter any PII, PHI or PCI data.

## Which option should I use?

| | GT hosted lab (recommended) | Your own computer |
|---|---|---|
| Setup | None | About 10 minutes with a prebuilt image; 20-40 minutes if it has to build |
| Needs | A browser, and the GT VPN off campus | Docker Desktop with **2+ CPUs, 3-4 GB memory, 8-15 GB free disk** |
| Works on | Anything | macOS (Apple Silicon or Intel), Windows 10/11 with WSL2, Linux |
| Admin account | Not available | Available (`admin` / `pass`) |

If you aren't sure, use the hosted lab. The setup script checks your machine
and tells you to use the hosted lab if it isn't up to it.

## Option A: GT hosted lab

- Provider portal: https://coc-cs6440.cc.gatech.edu/interface/login/login.php?site=default
- Patient portal: https://coc-cs6440.cc.gatech.edu/portal/

**Off campus:** open https://vpn.gatech.edu/, sign in with your GT account, choose
**Enter URL** in the top bar, and paste one of the links above.

## Option B: your own computer

1. **Install Docker.**
   - **macOS:** install Docker Desktop for Mac. Pick "Apple Silicon" or "Intel"
     to match your Mac (Apple menu > About This Mac).
   - **Windows:** install WSL2 and Ubuntu (`wsl --install` in an admin
     PowerShell), then Docker Desktop with the WSL2 backend. Run every command
     below **inside the Ubuntu terminal**, not PowerShell or Git Bash.
   - **Linux:** install Docker Engine and the Compose plugin.

   In Docker Desktop, open **Settings > Resources** and give Docker at least
   **2 CPUs and 4 GB of memory**.

2. **Get the lab and check your machine.**

   ```bash
   git clone https://github.com/gt-health/openemr.git cs6440-ehr-lab
   cd cs6440-ehr-lab/docker/gt-local
   cp .env.example .env
   ./manage.sh check
   ```

   Open `.env` in a text editor and replace the `change-me` passwords with
   anything you like. They only protect your local database.

   If `check` reports a problem it can't work around, it prints the hosted-lab
   links. Use Option A.

3. **Start it.**

   ```bash
   ./manage.sh start
   ```

   The first start builds or downloads the lab and loads the demo data. When it
   finishes it prints the address: **https://localhost:9380/**. Your browser
   will warn about the certificate once; this is expected for a local site, so
   accept it.

4. **Use it.** The start page opens the provider login and the patient portal
   in new tabs. Each login page has a **Demo role** dropdown that fills in the
   course accounts for you. The admin password has to be typed (`pass`).

## Day-to-day commands (run in `docker/gt-local`)

| Command | What it does |
|---|---|
| `./manage.sh stop` | Stop the lab. Your work is kept. |
| `./manage.sh start` | Start it again (about 15 seconds after the first time). |
| `./manage.sh status` | Is it running, and which address? |
| `./manage.sh reset` | Start over with fresh demo data (asks you to type `yes`). |
| `./manage.sh log` | Show the logs (Ctrl-C to quit). Attach these to an Ed post if something breaks. |

When you're done with the course, `./manage.sh reset` and then
`docker image rm cs6440-ehr-lab:local` free the space.

## Course accounts (synthetic)

| Provider login | Password | Portal login | Password | Email |
|---|---|---|---|---|
| admin (local only) | pass | Phil1 | phil | heya@invalid.email.com |
| physician | physician | Susan2 | susan | nana@invalid.email.com |
| clinician | clinician | | | |
| accountant | accountant | | | |
| receptionist | receptionist | | | |

## If something goes wrong

- **"port 9380 is already in use":** change `GT_HTTPS_PORT` and `GT_HTTP_PORT`
  in `.env`.
- **The build stops with "cannot allocate memory":** give Docker more memory
  (Settings > Resources), or use the hosted lab.
- **Anything else:** run `./manage.sh check` and `./manage.sh status`, and post
  the output privately to instructors on Ed Discussion.
