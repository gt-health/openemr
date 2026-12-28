# CS6440 EHR Lab (built on OpenEMR)

This is the **Georgia Tech CS6440 course fork** of [OpenEMR](https://github.com/openemr/openemr),
used as an academic sandbox for the Electronic Health Records lab.

> **Sandbox for academic use only.** Not for production or commercial use.
> All data is synthetic. **Do not use or enter PII, PHI or PCI data.**
>
> This is not an official OpenEMR release and is not affiliated with or endorsed
> by the OpenEMR project. "OpenEMR" is a trademark of its owner and is used here
> only to identify the software this lab is built on.

## Students

Follow the Lab 1 page on Canvas. The GT hosted lab is the recommended option. To
run the lab on your own computer (Mac with Apple Silicon or Intel, Windows with
WSL2, or Linux), read the **[student guide](../docs/gt-cs6440/STUDENT-SETUP.md)**. In short:

```bash
git clone -b gt-sandbox https://github.com/gt-health/openemr.git cs6440-ehr-lab
cd cs6440-ehr-lab/docker/gt-local
cp .env.example .env      # set the passwords
./manage.sh check         # tells you to use the hosted lab if your machine can't run it
./manage.sh start
```

## Instructors and maintainers

- [docker/gt-local/README.md](../docker/gt-local/README.md): commands and configuration
- [docs/gt-cs6440/DEPLOYMENT.md](../docs/gt-cs6440/DEPLOYMENT.md): hosted vs local, server sizing, upgrades
- [docs/gt-cs6440/GPL-COMPLIANCE.md](../docs/gt-cs6440/GPL-COMPLIANCE.md): GPL, trademark and data-use rules

## License

OpenEMR and this fork are licensed under the [GNU General Public License v3](../LICENSE).
The upstream project's own README is at [README.md](../README.md).
