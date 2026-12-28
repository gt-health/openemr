# GPL, trademark and data-use notes: GT CS6440 EHR lab (built on OpenEMR)

This page covers how the course build of OpenEMR (published at
https://github.com/gt-health/openemr, set up in `docker/gt-local/`) meets the
GNU General Public License and OpenEMR's trademark, and the rules for data in
the sandbox. It is a working checklist, not legal advice. Ask Georgia
Tech's Office of General Counsel or technology licensing office if the course
starts handing the software out in a new way.

## 1. What license applies

- OpenEMR is licensed under the **GNU General Public License, version 3**
  ([`LICENSE`](../../LICENSE) at the repository root). A few files carry other
  GPL-compatible licenses (LGPL 2.1 for phpGACL, MIT and others), as listed
  in [`.license-headers.yaml`](../../.license-headers.yaml).
- Everything added for the course is also **GPL-3.0**. That includes code,
  templates, scripts and the landing page.
- Third-party parts keep their own licenses:
  - Composer and npm dependencies, whose license files ship inside the image
    under `vendor/*/` and in the headers of the built `public/assets` files.
  - Alpine and PHP packages.
  - The **MariaDB** image. It is GPL-2.0 and runs unmodified as a separate
    program, so it is an *aggregate*, not part of OpenEMR (GPLv3 §5, last
    paragraph).
  - The **demo dataset** `demo_5_0_0_5.sql` from `openemr/openemr-devops`
    (GPL-3.0). It is pinned by commit and SHA-256 in the Dockerfile.

## 2. When the GPL's duties apply

| Activity | What the GPL requires |
|---|---|
| Running or changing it privately (one person's Mac) | Nothing beyond keeping the license (GPLv3 §2, §9) |
| Students cloning the course repository | They receive the source, so keep `LICENSE` and the notices in place |
| **Handing out the Docker image** (registry, file, VM) | This is "conveying" object code, so the corresponding source must go with it (§6). See below. |
| Hosting it for students over the network (the GT VPN URL) | GPLv3 doesn't treat network use as conveying (it is not the AGPL). We still give source links on the landing page. |

## 3. Checklist and how this build meets it

| GPLv3 term | How it's met |
|---|---|
| §4/§5: keep the copyright notices, the license text and the no-warranty statement | No upstream header was removed or edited. `LICENSE` is unchanged and ships in the image at `/var/www/localhost/htdocs/openemr/LICENSE`. |
| §5(a): modified files carry prominent notices with a date | Each changed upstream file has a "Modified 2026-12-27 by … (GT CS6440)" note in its header: `interface/login/login.php`, `portal/index.php`, `templates/login/partials/input/username.html.twig`. `git log` gives the full history. |
| §5(b)/(c): the modified work stays under GPL-3 and states so | New files carry `@license … GNU General Public License 3` headers: `src/Gt/*.php`, the two picker `.twig` files, and `docker/gt-local/landing/*`. Shell scripts and config carry a `License: GPL-3.0` comment. |
| §5(d): "Appropriate Legal Notices" in the interactive UI | The login page keeps upstream's "Acknowledgments, Licensing and Certification" link. The landing page footer states the GPL, the lack of warranty, and links to the license, the acknowledgements page and the source. |
| §6: corresponding source for object code | The image is built from this repository. It contains the full PHP, Twig and JS source as run. The compiled CSS comes from the SCSS in the repo. The build scripts are [`docker/gt-local/Dockerfile`](../../docker/gt-local/Dockerfile) and `manage.sh`. The exact commit is in the image label `org.opencontainers.image.revision`, in `/etc/gt-build-info` and in the landing page footer. |
| §7/§10: no further restrictions | The "academic use only" text is a **statement of what the sandbox is provided for and a warning**. It is not a license term and doesn't limit anyone's GPL rights; the landing page says so. Don't reword it as "licensed for non-commercial use only": that would be an extra restriction the GPL forbids. |
| §7(e): trademarks | The GPL grants no trademark rights. See §4 for how this build uses the name. |
| §15/§16: no warranty | The disclaimer dialog and footer say the software comes with no warranty. |

### If the course distributes the image

The workflow `.github/workflows/gt-lab-image.yml` does this: it builds
`ghcr.io/gt-health/cs6440-ehr-lab` (linux/amd64 and linux/arm64) from a commit
of this public repository. Publishing the image alongside that public source is
what GPLv3 §6(d) asks for: equivalent access to the corresponding source from
the same place. The image labels `org.opencontainers.image.source` and
`org.opencontainers.image.revision` point at that commit.

1. Push the tag to https://github.com/gt-health/openemr *before* or *with* the
   image, and keep both available for as long as the image is offered
   (§6(d): equivalent access to the source in the same place).
2. Don't delete old tags while their images are still in use.
3. Don't publish an image built from uncommitted changes. `manage.sh build`
   records `-dirty` in the version label if you do.

## 4. Trademark

"OpenEMR" is a trademark of its owner (USPTO registration 5630891 for the "O
OPENEMR" mark). As of December 2026 the project publishes no separate trademark
policy, so this build follows nominative fair use and the project's own stance
that uncoordinated derivatives must not look official:

- **Name of our thing:** "CS6440 EHR Lab", described as *built on* or *based
  on* OpenEMR. The image is `cs6440-ehr-lab`, not `openemr`. The repository is
  a fork named `openemr`, the normal convention for a GitHub fork, and its
  README says it is a course fork.
- **Statement of non-affiliation:** the start page footer, the image
  description label and this document say the build is not an official OpenEMR
  release and is not affiliated with or endorsed by the OpenEMR project.
- **No logo as our brand:** the OpenEMR logo appears only where the unmodified
  OpenEMR software shows it (its own login and portal pages). The course start
  page uses no OpenEMR logo.
- **No certification claims:** don't describe the lab as ONC-certified or as
  OpenEMR's product. The course build changes code, so upstream's certification
  doesn't carry over.
- **If in doubt** (for example a new public course site or logo use), ask the
  OpenEMR project (https://www.open-emr.org, community forum) before launch.

## 5. Data rules: synthetic only, no PII, PHI or PCI

This sandbox is for **academic use only**. It is not for production or
commercial use and has not been secured, validated or certified for clinical
care.

- **All data is synthetic.** The patients and users come from OpenEMR's public
  demo dataset.
- **Never enter or upload:**
  - **PII:** real names, addresses, phone numbers, emails, SSNs, MRNs, dates of
    birth of real people.
  - **PHI:** any real health information.
  - **PCI:** any real payment card number, even a "test" one from your own card.
- Places in the app that accept such data and need care:
  - The portal payment page `/portal/portal_payment.php`. It is still reachable
    by direct URL and shows card-number fields even though online payments are
    off (`portal_two_payments=0`). That is upstream behaviour.
  - Document and portal uploads.
  - Free-text notes and messages.
  - The demographics forms.
- Outgoing email, SMS, fax, e-prescribing and payment gateways are switched
  off, so nothing entered leaves the machine through them.

Where the notice appears:
- a dialog the user must acknowledge when the landing page (`/`) first loads
  in each browser session
- a banner on the landing page
- a banner on the provider login page and on the patient portal login page,
  shown whenever `OPENEMR_DEMO_LOGIN_PICKER=1`

## 6. Files added or changed for the course

| Path | New or changed | License |
|---|---|---|
| `docker/gt-local/**` (Dockerfile, compose, manage.sh, scripts, landing page) | new | GPL-3.0 |
| `src/Gt/DemoLoginAccount.php`, `DemoLoginAccounts.php`, `DemoLoginPickerMode.php` | new | GPL-3.0 |
| `.github/workflows/gt-lab-image.yml` | new | GPL-3.0 |
| `docker/release/openemr.sh` | changed: upgrade scripts are moved out of the web root instead of deleted (upstream bug fix) | GPL-3.0 |
| `templates/login/partials/input/demo_role_picker.html.twig` | new | GPL-3.0 |
| `templates/portal/login/demo_user_picker.html.twig` | new | GPL-3.0 |
| `templates/login/partials/input/username.html.twig` | changed (+ notice) | GPL-3.0 |
| `interface/login/login.php` | changed (+ notice) | GPL-3.0 |
| `portal/index.php` | changed (+ notice) | GPL-3.0 |
| `docs/gt-cs6440/*.md` | new | GPL-3.0 |
