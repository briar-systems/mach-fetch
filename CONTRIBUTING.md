# Contributing to mach-fetch

Thank you for your interest in contributing to mach-fetch. Be respectful,
constructive, and professional.


## Building

mach-fetch is built with the newest released Mach compiler that the `mach` range in
`mach.toml` allows, as CI does. Install one for your host and put `mach` on
`PATH`. mach's installer picks it when `MACH_VERSION` is set to that range.

```bash
git clone https://github.com/briar-systems/mach-fetch.git
cd mach-fetch
mach dep pull .
mach build .
```

The library artifact is `fetch`, whose entry is `src/lib/fetch.mach`.

Dependencies are `[dep.<name>]` tables in `mach.toml`, and the exact commit of
each is the committed gitlink under `dep/`. There is no lock file.
`mach dep pull .` realizes the committed pins and `mach dep update` moves them.


## Testing and formatting

```bash
mach test .
mach fmt --check .
```

The tree is canonical: `mach fmt .` must leave it unchanged before a pull
request is opened.

Unit tests cover the pieces that can be tested directly, each once, at the
layer that owns it. A table is checked by one test that walks its rows. There
are no regression tests: a defect is fixed in the code, and a test is added
only when the behaviour had no coverage. Checks that need outside tools, such
as agreement with reference implementations, round trips over a corpus and
validators, run locally and never in CI. CI builds every target and runs the
unit tests.


## Branching

- `main` is the only long-lived branch and the target of every pull request.
- `feat/<issue>` and `fix/<issue>` branch off `main` and return to it.
- Releases are `v*` tags on `main`.


## Commits

Commits are small, self-contained, and conventional. The issue number is the
scope:

```
fix(#1234): brief description

Longer explanation if needed.
```

The types are `feat`, `fix`, `docs`, `refactor`, `test`, `chore`, `style`,
`ci`, and `perf`. A breaking change marks the type with `!` before the colon:
`feat(#139)!: brief description`. A change with no issue uses `chore: ...` with
no scope, and a release commit is `chore(release): <version>`.


## Pull requests

- Open as a draft targeting `main`, and mark it ready when it is done.
- Link the issue with `Closes #N`.
- Leave `CHANGELOG.md` alone. The changelog is written from the merged
  commits when a release is cut.
- Say briefly what changed and which checks you ran. Every pull request runs
  CI on linux. To test a windows or darwin change before it merges, dispatch
  CI on the branch with `-f runners='["macos-15"]'` or another runner.
- Squash merge, so the pull request title is the conventional commit and its
  body the explanation.


## Issues

File issues through the templates and label them across these sets:

- SemVer magnitude: `patch`, `minor`, `major`
- Kind of work: `feature`, `fix`, `removal`, `chore`, `performance`
- Where: `testing`, `tooling`, `doc`
- Severity and state: `critical`, `blocked`, `parked`, `security`
- Discussion: `discussion`

There are no milestones. Work in flight is an open draft pull request, `parked`
marks an issue deliberately set aside until something changes, and every other
open issue is backlog. Themes are epic issues with native sub-issues.


## Versioning

mach-fetch follows [semantic versioning](https://semver.org/). A release bump updates
`[project].version` in `mach.toml` in a `chore(release): X.Y.Z` pull request,
and the tag `vX.Y.Z` is created on its merge commit on `main`. CD refuses a tag
that is not on `main`.


## License

By contributing, you agree that your contributions will be licensed under the
[MIT License](LICENSE).
