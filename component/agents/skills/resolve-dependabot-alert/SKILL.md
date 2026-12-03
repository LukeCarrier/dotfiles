---
name: resolve-dependabot-alert
description: Fix a Dependabot security alert for an npm, pnpm or bun project. Load when given a Dependabot alert URL or number, or asked to fix a dependency vulnerability.
---

## Orient

Fetch the alert to get the package name, vulnerable range, and first patched version.

Prefer the GitHub MCP Dependabot tool (`github_get_dependabot_alert`, or
`github_list_dependabot_alerts` for a sweep) when it is available and
authenticated. If the tool is unavailable or returns an auth error, fall back to
the `gh` CLI:

```
gh api repos/$(gh repo view --json nameWithOwner --jq .nameWithOwner)/dependabot/alerts/<number>
```

If a Dependabot alert URL is given (e.g. `https://github.com/org/repo/security/dependabot/93`), extract the number from the URL.

The Dependabot tool may become available after the GitHub MCP configuration is
reloaded; retry it before falling back to `gh`.

Extract from the response:
- `dependency.package.ecosystem` — must be `npm`; exit if not
- `dependency.package.name` — the vulnerable package
- `dependency.manifest_path` — which lockfile the alert is for
- `security_vulnerability.vulnerable_version_range`
- `security_vulnerability.first_patched_version.identifier`

When sweeping many alerts, group them by package and take the highest first
patched version per major line. Several alerts usually collapse into one bump.

## Identify the package manager

Look at which lockfiles are committed. A repo can have more than one, e.g.
`package-lock.json` and `bun.lock`. Alerts are raised per lockfile, and
`bun.lock` alerts show a CI runner path like
`home/runner/work/<repo>/<repo>/bun.lock`. Fix every lockfile, not just the one
the alert names.

| Lockfile            | Section to follow |
| ------------------- | ----------------- |
| `pnpm-lock.yaml`    | pnpm              |
| `package-lock.json` | npm               |
| `bun.lock`          | bun               |

## Scan the lockfile

Confirm a vulnerable version is present before making any change. Record every
resolved copy and the semver range each parent requests. Packages often appear
on more than one major line (e.g. `minimatch@3` and `minimatch@10`), and the
alert may affect only one of them.

## Apply the fix

Prefer, in order:

1. A direct dependency: bump its range in `package.json`.
2. A transitive dependency whose parents' ranges already allow the patched
   version: refresh the lockfile without adding an override.
3. Otherwise add an override.

Only bump what the alert needs. Don't bump sibling packages (e.g.
`eslint-config-next` alongside `next`) unless they're required. They pull in
unrelated transitive changes.

### pnpm

This workspace uses a **pnpm catalog** in `pnpm-workspace.yaml` as the single source of truth for shared dep versions.

**Case A — package is already in the catalog**: bump its version to `^<first_patched_version>`.

**Case B — package is not in the catalog**: add it as `<name>: '^<first_patched_version>'` under the existing security-fix entries. Add a comment referencing the alert number on the line above, matching the style of adjacent entries.

Then run `pnpm install`.

### npm

- Direct: edit `package.json`, then `npm install --package-lock-only`.
- Transitive, in range: `npm update <pkg> --package-lock-only`.
- Override: add `"overrides": { "<pkg>": "^<patched>" }`. Scope it to one
  parent with a nested override (`{ "<parent>": { "<pkg>": "^<patched>" } }`)
  when other major lines of the package must stay put.

### bun

bun has no command to refresh a single transitive dependency. `bun update` only
touches direct dependencies.

- Direct: edit `package.json`, then `bun install --lockfile-only`.
- Transitive, single major line: add a top-level `overrides` entry. bun and npm
  both read it, so one edit fixes both lockfiles.
- **Never delete entries from `bun.lock` to force re-resolution.** bun then
  re-resolves the whole tree: hundreds of unrelated bumps, and possibly a
  lockfile format migration.
- Nested overrides (`{ "<parent>": { "<pkg>": ... } }`) work, but:
  - bun keys them by parent **name only**, not version. An override under
    `minimatch` hits `minimatch@3` and `minimatch@11` alike.
  - They bump `bun.lock` to `lockfileVersion: 3`, which older bun versions
    reject (`warn: Ignoring lockfile`). Check with the user before accepting a
    format bump, and check which bun CI, the deploy platform (e.g. Vercel) and
    the repo's dev shell use.
- When neither override shape can target the right copies, hand-edit the
  `bun.lock` entry to an in-range patched version. Take `dist.integrity` and
  `dependencies` from `npm view <pkg>@<version> dist.integrity dependencies --json`.
  Then confirm `bun install --lockfile-only` reports no changes and
  `bun install --frozen-lockfile` succeeds.
- Downgrading a direct dependency doesn't roll back its transitive dependencies
  that are still in range. Compare them with the base revision and restore its
  entries where they drifted.

bun may not be on `PATH`. Use the repo's dev shell or `nix shell nixpkgs#bun`,
and record which version wrote the lockfile.

## Verify

After install, grep every lockfile for the package name and confirm:
- No vulnerable version is present
- The resolved version is >= the first patched version
- The lockfile format version hasn't changed unexpectedly (`head -3 bun.lock`)
- The diff is proportionate: a single bump touches a few lines, not hundreds

Then check that the application still works. Use the package manager CI uses, a
clean install from the lockfile, and the project's scripts:

- Install with the frozen lockfile (`npm ci`, `pnpm install --frozen-lockfile`,
  `bun install --frozen-lockfile`)
- Typecheck, lint, build, and run tests where they exist
- Smoke-test the built app if practical (start it, request key routes)

Compare any failure against the base revision before you call it pre-existing
(e.g. `jj workspace add <dir> -r main@origin` and run the same commands there).
Lint rule changes from transitive plugin bumps are a common regression.
Do this per bump when committing a series, or bisect at the end.
