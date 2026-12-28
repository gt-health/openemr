# Upstream OpenEMR workflows (inactive in this fork)

GitHub only runs workflows in `.github/workflows/`. The upstream OpenEMR
project's CI, release and bot workflows were moved here so they never run in
the CS6440 course fork: they would use Actions minutes, and many expect
upstream secrets. The only active workflow is `.github/workflows/gt-lab-image.yml`,
which runs only when started by hand or by a `cs6440-*` tag.

When upstream changes are merged in, git's rename detection usually puts
upstream changes to these files (and new upstream workflows) in this folder.
After a merge, check that `.github/workflows/` still holds only
`gt-lab-image.yml`:

    ls .github/workflows/

To restore an upstream workflow, move it back with `git mv`.
