# CS6440 Lab 1: running the EHR lab on your own computer

> **Sandbox for academic use only.** Not for production or commercial use.
> Everything in it is synthetic. **Do not use or enter any PII, PHI or PCI data**:
> no real names, contact details, health information or payment card numbers.

The **GT hosted lab is the recommended option** (see the Lab 1 page on Canvas).
Running it yourself is optional. A setup script checks your computer first and
tells you to use the hosted lab if your computer isn't up to it.

## Does my computer work?

| Your computer | Supported | How Docker runs |
|---|---|---|
| Mac with Apple Silicon (M1, M2, M3, M4) | Yes | Docker Desktop for Mac (Apple Silicon) |
| Mac with Intel | Yes | Docker Desktop for Mac (Intel) |
| Windows 10/11, Intel or AMD | Yes | Docker Desktop with WSL2 + Ubuntu |
| Windows 11 on ARM (Snapdragon) | Yes | Docker Desktop with WSL2 + Ubuntu |
| Linux, x86-64 or ARM64 | Yes | Docker Engine + Compose plugin |
| Chromebook, iPad, older 32-bit PCs | No | Use the hosted lab |

You need **2+ CPUs, 4 GB of memory for Docker, and about 8 GB of free disk**.
The lab downloads one image of about 330 MB, prebuilt for both Intel and Apple
Silicon/ARM. Docker picks the right one automatically. If the download isn't
available, it builds on your computer instead. That takes 15-30 minutes and
needs about 15 GB of free disk.

Not sure which Mac you have? Apple menu > **About This Mac**: "Chip: Apple M…"
means Apple Silicon; "Processor: Intel…" means Intel.

## Option A: GT hosted lab (recommended)

- Provider portal: https://coc-cs6440.cc.gatech.edu/interface/login/login.php?site=default
- Patient portal: https://coc-cs6440.cc.gatech.edu/portal/

**Off campus:** open https://vpn.gatech.edu/, sign in with your GT account,
choose **Enter URL** in the top bar, and paste one of the links above.

## Option B: your own computer

### 1. Install Docker

- **Mac:** install [Docker Desktop](https://www.docker.com/products/docker-desktop/)
  and pick the Apple Silicon or Intel download to match your Mac.
- **Windows:**
  1. In PowerShell (as Administrator), run `wsl --install`, then restart.
  2. Open **Ubuntu** from the Start menu and create your Linux user.
  3. Install Docker Desktop and, in **Settings > Resources > WSL integration**,
     turn on Ubuntu.
  4. Run **every command below in the Ubuntu terminal**, not PowerShell or Git
     Bash, and keep the lab inside your Linux home folder (`cd ~`).
- **Linux:** install Docker Engine and the Compose plugin for your distribution,
  and add your user to the `docker` group.

In Docker Desktop, open **Settings > Resources** and give Docker at least **2
CPUs and 4 GB of memory**.

### 2. Get the lab and check your computer

```bash
git clone -b gt-sandbox https://github.com/gt-health/openemr.git cs6440-ehr-lab
cd cs6440-ehr-lab/docker/gt-local
cp .env.example .env
./manage.sh check
```

Open `.env` in a text editor and replace the three `change-me` passwords with
anything you like. They only protect the database on your computer.

`check` prints one line per item:
- **`[ OK ]`** means that item is fine.
- **`[FIX ]`** is something you can fix: for example, start Docker Desktop.
- **`[FAIL]`** means your computer can't run the lab. The script then shows
  the hosted-lab links: use Option A.

### 3. Start it

```bash
./manage.sh start
```

The first start downloads the lab, installs it and loads the demo data, which
takes a few minutes. When it's done it prints the address:
**https://localhost:9380/**.

Your browser will warn about the certificate. That's expected for a site on
your own computer: choose **Advanced > Proceed** (in Safari, **Show Details >
visit this website**).

### 4. Use it

1. The start page shows an academic-use notice. Read it and click **I understand**.
2. The two buttons open the **provider login** and the **patient portal** in new tabs.
3. On each login page, pick an account from the **Demo role** dropdown. It
   fills in the username and password for you. The admin password is the one
   exception: type it yourself (`pass`).

## Everyday commands (run inside `docker/gt-local`)

| Command | What it does |
|---|---|
| `./manage.sh stop` | Stop the lab. Your work is kept. |
| `./manage.sh start` | Start it again (about 15 seconds after the first time). |
| `./manage.sh status` | Is it running, at what address, and how much memory it uses. |
| `./manage.sh reset` | Start over with fresh demo data (type `yes` to confirm). |
| `./manage.sh update` | Download the newest version of the lab. Your work is kept. |
| `./manage.sh log` | Show the logs (Ctrl-C to quit). |

When the course is over, free the space with `./manage.sh reset`, then
`./manage.sh stop` and `docker image prune`. Don't run
`docker system prune --volumes`: it deletes **every** Docker project on your
computer, not just this one.

## Course accounts (synthetic)

| Provider login | Password | Portal login | Password | Email |
|---|---|---|---|---|
| admin (own computer only) | pass | Phil1 | phil | heya@invalid.email.com |
| physician | physician | Susan2 | susan | nana@invalid.email.com |
| clinician | clinician | | | |
| accountant | accountant | | | |
| receptionist | receptionist | | | |

## If something goes wrong

| You see | Do this |
|---|---|
| `Docker is not running` | Start Docker Desktop, wait until it says "running", and try again. |
| `port 9380 is already in use` | Change `GT_HTTPS_PORT` and `GT_HTTP_PORT` in `.env` (for example 9480 and 8480). |
| `cannot allocate memory` while building | Give Docker more memory (Settings > Resources), or use the hosted lab. |
| `permission denied` on `./manage.sh` | Run `chmod +x manage.sh`, or use `bash manage.sh start`. |
| On Windows: `bash\r` or `$'\r'` errors | You cloned in Windows, not Ubuntu. Clone again inside the Ubuntu terminal. |
| Anything else | Post the output of `./manage.sh check` and `./manage.sh status` privately to the instructors on Ed Discussion. |

*About this software:* the lab is built on the open-source
[OpenEMR](https://www.open-emr.org/) project under the GNU GPL v3. It isn't an
official OpenEMR release and isn't affiliated with or endorsed by the OpenEMR
project. The source is this repository.
