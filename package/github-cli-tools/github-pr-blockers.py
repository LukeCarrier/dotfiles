#!/usr/bin/env python3
"""Explain what is stopping a GitHub pull request from merging.

Reads the pull request, the rules on its base branch (active rulesets and
classic branch protection), its reviews, checks and review threads, and the
base branch's CODEOWNERS through `gh`, then reports each requirement and
whether the pull request meets it.
"""

from __future__ import annotations

import argparse
import contextlib
import json
import re
import subprocess
import sys
from collections import Counter
from collections.abc import Callable, Iterable
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from typing import Any
from urllib.parse import quote, urlparse

BLOCK, WARN, OK, INFO = "block", "warn", "ok", "info"
LEVELS = (BLOCK, WARN, OK, INFO)
SYMBOLS = {BLOCK: "✗", WARN: "!", OK: "✓", INFO: "·"}

# GitHub reads the first of these that exists on the base branch.
CODEOWNERS_PATHS = (".github/CODEOWNERS", "CODEOWNERS", "docs/CODEOWNERS")

# Rule types that never stop a pull request from merging.
IGNORED_RULES = frozenset(
    {
        "copilot_code_review",
        "creation",
        "deletion",
        "non_fast_forward",
        "repository_create",
        "repository_delete",
        "repository_name",
        "repository_transfer",
        "repository_visibility",
    }
)

RULE_LABELS = {
    "merge_queue": "merge queue",
    "required_deployments": "successful deployments",
    "required_linear_history": "linear history",
    "required_signatures": "signed commits",
    "update": "restricted updates",
}

PASSING_CONCLUSIONS = frozenset({"SUCCESS", "NEUTRAL", "SKIPPED"})
CAN_BYPASS = frozenset({"always", "pull_requests_only", "exempt"})

PULL_REQUEST_QUERY = """
query PullRequest($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    defaultBranchRef { name }
    pullRequest(number: $number) {
      number title url state isDraft changedFiles
      author { login }
      mergeable mergeStateStatus reviewDecision viewerCanMergeAsAdmin
      baseRefName headRefName headRefOid
      baseRef {
        target { oid }
        refUpdateRule {
          pattern requiredApprovingReviewCount requiresCodeOwnerReviews
          requiresConversationResolution requiredStatusCheckContexts
          requiresSignatures requiresLinearHistory
        }
      }
      latestOpinionatedReviews(first: 100) {
        nodes { state authorCanPushToRepository author { login } }
      }
      reviewRequests(first: 100) {
        nodes {
          asCodeOwner
          requestedReviewer {
            ... on User { login }
            ... on Bot { login }
            ... on Mannequin { login }
            ... on Team { combinedSlug }
          }
        }
      }
      reviewThreads(first: 100) {
        pageInfo { hasNextPage }
        nodes { isResolved path }
      }
      commits(last: 1) {
        nodes {
          commit {
            statusCheckRollup {
              contexts(first: 100) {
                pageInfo { hasNextPage }
                nodes {
                  ... on CheckRun {
                    name status conclusion startedAt
                    isRequired(pullRequestNumber: $number)
                    checkSuite { app { databaseId } }
                  }
                  ... on StatusContext {
                    context state createdAt
                    isRequired(pullRequestNumber: $number)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
"""

# Reading the whole rule needs admin access, so it is a query of its own.
BRANCH_PROTECTION_QUERY = """
query BranchProtection($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      baseRef {
        branchProtectionRule {
          pattern isAdminEnforced lockBranch
          requiresApprovingReviews requiredApprovingReviewCount
          requiresCodeOwnerReviews dismissesStaleReviews requireLastPushApproval
          requiresConversationResolution
          requiresStatusChecks requiresStrictStatusChecks
          requiredStatusChecks { context app { databaseId } }
          requiresCommitSignatures requiresLinearHistory
          requiresDeployments requiredDeploymentEnvironments
        }
      }
    }
  }
}
"""


class GhError(Exception):
    @property
    def not_found(self) -> bool:
        return "HTTP 404" in str(self)


class Gh:
    """Runs `gh`, which owns authentication."""

    def __init__(self, host: str | None = None) -> None:
        self.host = host

    def cli(self, *args: str) -> str:
        result = subprocess.run(
            ["gh", *args], capture_output=True, text=True, check=False
        )
        if result.returncode != 0:
            raise GhError(result.stderr.strip() or f"gh {args[0]} failed")
        return result.stdout

    def rest(
        self,
        path: str,
        *,
        paginate: bool = False,
        raw: bool = False,
        jq: str | None = None,
    ) -> Any:
        args = [path]
        if paginate:
            args += ["--paginate", "--slurp"]
        if raw:
            args += ["--header", "Accept: application/vnd.github.raw"]
        if jq:
            args += ["--jq", jq]
        output = self._api(*args)
        if raw:
            return output
        value = json.loads(output)
        if paginate:
            return [
                item
                for page in value
                for item in (page if isinstance(page, list) else [page])
            ]
        return value

    def graphql(self, query: str, **variables: str | int) -> dict[str, Any]:
        args = ["graphql", "--raw-field", f"query={query}"]
        for key, value in variables.items():
            flag = "--field" if isinstance(value, int) else "--raw-field"
            args += [flag, f"{key}={value}"]
        return json.loads(self._api(*args))["data"]

    def _api(self, *args: str) -> str:
        host = ("--hostname", self.host) if self.host else ()
        return self.cli("api", *host, *args)


@dataclass
class Finding:
    level: str
    summary: str
    details: list[str] = field(default_factory=list)


@dataclass
class OwnerRule:
    line: int
    pattern: str
    owners: list[str]
    regex: re.Pattern[str]


@dataclass
class Requirements:
    """What the active rules on the base branch ask of a pull request.

    Each requirement keeps the rules that ask for it, so a finding can say
    where it comes from.
    """

    approvals: int = 0
    approval_sources: list[str] = field(default_factory=list)
    flags: dict[str, list[str]] = field(default_factory=dict)
    checks: dict[str, dict[str, Any]] = field(default_factory=dict)
    deployments: dict[str, list[str]] = field(default_factory=dict)
    required_reviewers: list[tuple[str, dict[str, Any]]] = field(default_factory=list)
    unevaluated: list[str] = field(default_factory=list)

    def flag(self, name: str, source: str) -> None:
        self.flags.setdefault(name, []).append(source)


def parse_pr_ref(ref: str) -> tuple[str | None, str | None, int]:
    """Split a pull request URL, OWNER/REPO#N, #N or N into host, repo and number."""
    if "://" in ref:
        url = urlparse(ref)
        match = re.match(r"/([^/]+)/([^/]+)/pull/(\d+)(?:/|$)", url.path)
        if not match:
            raise ValueError(f"not a pull request URL: {ref}")
        host = None if url.hostname == "github.com" else url.hostname
        return host, f"{match[1]}/{match[2]}", int(match[3])
    match = re.fullmatch(r"(?:([^/#\s]+/[^/#\s]+)#)?#?(\d+)", ref)
    if not match:
        raise ValueError(f"not a pull request number or URL: {ref}")
    return None, match[1], int(match[2])


def split_repo(value: str) -> tuple[str | None, str]:
    """Split [HOST/]OWNER/REPO into host and OWNER/REPO."""
    parts = value.split("/")
    if len(parts) == 3 and all(parts):
        return parts[0], f"{parts[1]}/{parts[2]}"
    if len(parts) == 2 and all(parts):
        return None, value
    raise ValueError(f"expected [HOST/]OWNER/REPO: {value}")


def resolve_pr(
    gh: Gh, ref: str | None, repo: str | None
) -> tuple[str | None, str, int]:
    repo_args = ("--repo", repo) if repo else ()
    if ref is None:
        ref = gh.cli("pr", "view", *repo_args, "--json", "url", "--jq", ".url").strip()
    host, ref_repo, number = parse_pr_ref(ref)
    if ref_repo is None:
        if repo:
            host, ref_repo = split_repo(repo)
        else:
            url = urlparse(
                gh.cli("repo", "view", "--json", "url", "--jq", ".url").strip()
            )
            host = None if url.hostname == "github.com" else url.hostname
            ref_repo = url.path.strip("/")
    return host, ref_repo, number


def split_words(line: str) -> list[str]:
    """Split on whitespace that no backslash escapes, keeping the escapes."""
    words, word, escaped = [], "", False
    for char in line:
        if escaped:
            word, escaped = word + char, False
        elif char == "\\":
            word, escaped = word + char, True
        elif char.isspace():
            if word:
                words.append(word)
            word = ""
        else:
            word += char
    if word:
        words.append(word)
    return words


def pattern_regex(pattern: str) -> re.Pattern[str]:
    """Translate a CODEOWNERS pattern: gitignore syntax without negation or ranges."""
    directory = pattern.endswith("/")
    body = pattern.strip("/")
    anchored = pattern.startswith("/") or "/" in body
    parts, index = [], 0
    while index < len(body):
        if body[index] == "\\" and index + 1 < len(body):
            parts.append(re.escape(body[index + 1]))
            index += 2
        elif body.startswith("**/", index):
            parts.append("(?:.*/)?")
            index += 3
        elif body.startswith("**", index):
            parts.append(".*")
            index += 2
        else:
            parts.append(
                {"*": "[^/]*", "?": "[^/]"}.get(body[index], re.escape(body[index]))
            )
            index += 1
    if directory:
        tail = "/.*"
    elif re.search(r"(?<!\\)[*?]", body.rsplit("/", 1)[-1]):
        # docs/* owns the files in docs, not those in its subdirectories.
        tail = ""
    else:
        tail = "(?:/.*)?"
    return re.compile(("" if anchored else "(?:.*/)?") + "".join(parts) + tail)


def parse_codeowners(
    text: str, errors: Iterable[dict[str, Any]] = ()
) -> tuple[list[OwnerRule], dict[int, list[str]]]:
    """Read CODEOWNERS, leaving out the lines and owners GitHub reports as invalid.

    Returns the rules, and notes on what was left out by line number.
    """
    bad_lines: set[int] = set()
    bad_owners: dict[int, set[str]] = {}
    notes: dict[int, list[str]] = {}
    for error in errors:
        line, kind = error.get("line"), error.get("kind") or "error"
        source, column = error.get("source") or "", error.get("column") or 0
        words = source[column - 1 :].split() if column > 0 else []
        if "owner" in kind.lower() and words:
            bad_owners.setdefault(line, set()).add(words[0])
            notes.setdefault(line, []).append(f"{words[0]} is ignored: {kind}")
        else:
            bad_lines.add(line)
            notes.setdefault(line, []).append(f"the line is ignored: {kind}")
    rules = []
    for number, raw in enumerate(text.splitlines(), start=1):
        words = split_words(raw)
        if not words or words[0].startswith("#") or number in bad_lines:
            continue
        owners = []
        for word in words[1:]:
            if word.startswith("#"):
                break
            if word not in bad_owners.get(number, ()):
                owners.append(word)
        rules.append(OwnerRule(number, words[0], owners, pattern_regex(words[0])))
    return rules, notes


def owning_rule(path: str, rules: list[OwnerRule]) -> OwnerRule | None:
    """The last matching rule wins, even one that names no owners."""
    for rule in reversed(rules):
        if rule.regex.fullmatch(path):
            return rule
    return None


def owner_key(owner: str) -> str:
    """A lower-case login, ORG/TEAM or email address to compare owners by."""
    return owner.removeprefix("@").lower()


def owned_changes(
    data: dict[str, Any],
) -> tuple[list[tuple[OwnerRule, list[str]]], dict[int, list[str]]]:
    """Group the changed files that have owners by the CODEOWNERS rule owning them."""
    codeowners = data.get("codeowners")
    if not codeowners:
        return [], {}
    rules, notes = parse_codeowners(codeowners["text"], codeowners["errors"])
    groups: dict[int, tuple[OwnerRule, list[str]]] = {}
    for file in data["files"]:
        rule = owning_rule(file["filename"], rules)
        if rule and rule.owners:
            groups.setdefault(rule.line, (rule, []))[1].append(file["filename"])
    return [groups[line] for line in sorted(groups)], notes


def ref_pattern_matches(pattern: str, ref: str, default_branch: str | None) -> bool:
    if pattern == "~ALL":
        return True
    if pattern == "~DEFAULT_BRANCH":
        return ref == f"refs/heads/{default_branch}"
    tokens = {"**": ".*", "*": "[^/]*", "?": "[^/]"}
    regex = "".join(
        tokens.get(part, re.escape(part)) for part in re.split(r"(\*\*|\*|\?)", pattern)
    )
    return re.fullmatch(regex, ref) is not None


def ruleset_targets(
    ruleset: dict[str, Any], branch: str, default_branch: str | None
) -> bool:
    condition = (ruleset.get("conditions") or {}).get("ref_name") or {}
    ref = f"refs/heads/{branch}"
    return any(
        ref_pattern_matches(pattern, ref, default_branch)
        for pattern in condition.get("include") or []
    ) and not any(
        ref_pattern_matches(pattern, ref, default_branch)
        for pattern in condition.get("exclude") or []
    )


def protection_rules(
    protection: dict[str, Any] | None, full: bool
) -> list[dict[str, Any]]:
    """Express classic branch protection as ruleset rules.

    Without admin access GitHub only shows what the rule asks of the viewer
    (its refUpdateRule), which is all `full` False can describe.
    """
    if not protection:
        return []
    if full:
        reviews = bool(protection.get("requiresApprovingReviews"))
        pull_request = {
            "required_approving_review_count": (
                (protection.get("requiredApprovingReviewCount") or 0) if reviews else 0
            ),
            "require_code_owner_review": reviews
            and protection.get("requiresCodeOwnerReviews"),
            "dismiss_stale_reviews_on_push": reviews
            and protection.get("dismissesStaleReviews"),
            "require_last_push_approval": reviews
            and protection.get("requireLastPushApproval"),
            "required_review_thread_resolution": protection.get(
                "requiresConversationResolution"
            ),
        }
        checks = [
            {
                "context": check["context"],
                "integration_id": (check.get("app") or {}).get("databaseId"),
            }
            for check in protection.get("requiredStatusChecks") or []
        ]
        if not protection.get("requiresStatusChecks"):
            checks = []
        strict = protection.get("requiresStrictStatusChecks")
        signatures = protection.get("requiresCommitSignatures")
        environments = protection.get("requiredDeploymentEnvironments") or []
        if not protection.get("requiresDeployments"):
            environments = []
        locked = protection.get("lockBranch")
    else:
        pull_request = {
            "required_approving_review_count": protection.get(
                "requiredApprovingReviewCount"
            )
            or 0,
            "require_code_owner_review": protection.get("requiresCodeOwnerReviews"),
            "required_review_thread_resolution": protection.get(
                "requiresConversationResolution"
            ),
        }
        checks = [
            {"context": context}
            for context in protection.get("requiredStatusCheckContexts") or []
        ]
        strict = False
        signatures = protection.get("requiresSignatures")
        environments = []
        locked = False

    rules: list[dict[str, Any]] = []

    def add(kind: str, parameters: dict[str, Any] | None = None) -> None:
        rules.append(
            {"type": kind, "parameters": parameters, "source": "branch protection"}
        )

    if any(pull_request.values()):
        add("pull_request", pull_request)
    if checks:
        add(
            "required_status_checks",
            {
                "required_status_checks": checks,
                "strict_required_status_checks_policy": strict,
            },
        )
    if signatures:
        add("required_signatures")
    if protection.get("requiresLinearHistory"):
        add("required_linear_history")
    if environments:
        add("required_deployments", {"required_deployment_environments": environments})
    if locked:
        add("update")
    return rules


def active_rules(data: dict[str, Any]) -> list[dict[str, Any]]:
    rules = []
    for rule in data["rules"]:
        ruleset = data["rulesets"].get(rule.get("ruleset_id")) or {}
        name = ruleset.get("name") or f"#{rule.get('ruleset_id')}"
        rules.append({**rule, "source": f'ruleset "{name}"'})
    return rules + protection_rules(data["protection"], data["protection_full"])


def build_requirements(rules: list[dict[str, Any]]) -> Requirements:
    """Layer rules the way GitHub does: the strictest of each requirement wins."""
    req = Requirements()
    for rule in rules:
        kind, params, source = (
            rule["type"],
            rule.get("parameters") or {},
            rule["source"],
        )
        if kind in IGNORED_RULES:
            continue
        if kind == "pull_request":
            count = params.get("required_approving_review_count") or 0
            if count > req.approvals:
                req.approvals, req.approval_sources = count, [source]
            elif count and count == req.approvals:
                req.approval_sources.append(source)
            for param, name in (
                ("require_code_owner_review", "code_owners"),
                ("require_last_push_approval", "last_push"),
                ("required_review_thread_resolution", "threads"),
                ("require_extra_approval_for_unattributed_changes", "unattributed"),
                ("ignore_approvals_from_contributors", "ignore_contributors"),
            ):
                if params.get(param):
                    req.flag(name, source)
            for reviewer in params.get("required_reviewers") or []:
                req.required_reviewers.append((source, reviewer))
        elif kind == "required_status_checks":
            checks = params.get("required_status_checks") or []
            for check in checks:
                spec = req.checks.setdefault(
                    check["context"],
                    {"integration_id": check.get("integration_id"), "sources": []},
                )
                spec["sources"].append(source)
            if checks and params.get("strict_required_status_checks_policy"):
                req.flag("strict", source)
        elif kind == "required_deployments":
            for environment in params.get("required_deployment_environments") or []:
                req.deployments.setdefault(environment, []).append(source)
        elif kind == "required_signatures":
            req.flag("signatures", source)
        elif kind == "required_linear_history":
            req.flag("linear_history", source)
        elif kind == "merge_queue":
            req.flag("merge_queue", source)
        elif kind == "update":
            req.flag("locked", source)
        else:
            req.unevaluated.append(f"{kind} ({source})")
    return req


def fetch_all(fetch: Callable[[Any], Any], keys: list[Any]) -> dict[Any, Any]:
    with ThreadPoolExecutor(max_workers=8) as pool:
        return dict(zip(keys, pool.map(fetch, keys), strict=True))


def branch_protection(
    gh: Gh, variables: dict[str, Any], pr: dict[str, Any]
) -> tuple[dict[str, Any] | None, bool]:
    """The base branch's classic protection, and whether it is the whole rule."""
    view = (pr.get("baseRef") or {}).get("refUpdateRule")
    try:
        response = gh.graphql(BRANCH_PROTECTION_QUERY, **variables)
    except GhError:
        return view, False
    rule = ((response["repository"]["pullRequest"] or {}).get("baseRef") or {}).get(
        "branchProtectionRule"
    )
    return (rule, True) if rule else (view, False)


def fetch_codeowners(gh: Gh, repo: str, base: str) -> dict[str, Any] | None:
    ref = quote(base, safe="")
    for path in CODEOWNERS_PATHS:
        try:
            text = gh.rest(f"repos/{repo}/contents/{path}?ref={ref}", raw=True)
        except GhError as error:
            if error.not_found:
                continue
            raise
        try:
            errors = gh.rest(f"repos/{repo}/codeowners/errors?ref={ref}")["errors"]
        except GhError:
            errors = []
        return {"path": path, "text": text, "errors": errors}
    return None


def collect(gh: Gh, repo: str, number: int) -> dict[str, Any]:
    """Read everything the report needs."""
    owner, name = repo.split("/")
    variables = {"owner": owner, "name": name, "number": number}
    repository = gh.graphql(PULL_REQUEST_QUERY, **variables)["repository"]
    pr = repository["pullRequest"]
    data: dict[str, Any] = {
        "repo": repo,
        "pr": pr,
        "default_branch": (repository.get("defaultBranchRef") or {}).get("name"),
    }
    if pr["state"] != "OPEN":
        return data

    base = pr["baseRefName"]
    data["protection"], data["protection_full"] = branch_protection(gh, variables, pr)
    data["rules"] = gh.rest(
        f"repos/{repo}/rules/branches/{quote(base, safe='')}?per_page=100",
        paginate=True,
    )

    def ruleset(ruleset_id: int) -> dict[str, Any] | None:
        try:
            return gh.rest(f"repos/{repo}/rulesets/{ruleset_id}")
        except GhError:
            return None

    listed = gh.rest(
        f"repos/{repo}/rulesets?includes_parents=true&per_page=100", paginate=True
    )
    ids = [
        item["id"]
        for item in listed
        if item.get("target") == "branch" and item.get("enforcement") != "disabled"
    ]
    data["rulesets"] = {
        key: value for key, value in fetch_all(ruleset, ids).items() if value
    }
    data["files"] = gh.rest(
        f"repos/{repo}/pulls/{number}/files?per_page=100", paginate=True
    )
    data["behind_by"] = None
    base_oid = ((pr.get("baseRef") or {}).get("target") or {}).get("oid")
    if base_oid:
        with contextlib.suppress(GhError):
            data["behind_by"] = gh.rest(
                f"repos/{repo}/compare/{base_oid}...{pr['headRefOid']}?per_page=1",
                jq=".behind_by",
            )
    data["codeowners"] = fetch_codeowners(gh, repo, base)

    req = build_requirements(active_rules(data))
    data["teams"] = {}
    if "code_owners" in req.flags:
        teams = sorted(
            {
                owner_key(owner)
                for rule, _ in owned_changes(data)[0]
                for owner in rule.owners
                if "/" in owner
            }
        )

        def members(team: str) -> list[str] | None:
            org, slug = team.split("/", 1)
            try:
                found = gh.rest(
                    f"orgs/{org}/teams/{slug}/members?per_page=100", paginate=True
                )
            except GhError:
                return None
            return [member["login"] for member in found]

        data["teams"] = fetch_all(members, teams)
    data["commits"] = None
    if {"signatures", "ignore_contributors"} & req.flags.keys():
        data["commits"] = gh.rest(
            f"repos/{repo}/pulls/{number}/commits?per_page=100", paginate=True
        )
    return data


def login(actor: dict[str, Any] | None) -> str:
    return (actor or {}).get("login") or "ghost"


def plural(count: int, noun: str) -> str:
    return f"{count} {noun}" if count == 1 else f"{count} {noun}s"


def required_by(sources: Iterable[str]) -> str:
    return "required by " + ", ".join(dict.fromkeys(sources))


def name_list(names: Iterable[str], limit: int = 12) -> str:
    names = sorted(names, key=str.lower)
    if len(names) > limit:
        return ", ".join(names[:limit]) + f" and {len(names) - limit} more"
    return ", ".join(names)


def approvals(data: dict[str, Any], req: Requirements) -> tuple[list[str], list[str]]:
    """Logins whose approval counts, and approvals that do not, with why."""
    contributors = set()
    if "ignore_contributors" in req.flags:
        contributors = {
            login(commit.get(role)).lower()
            for commit in data.get("commits") or []
            for role in ("author", "committer")
        }
    counted, ignored = [], []
    for review in data["pr"]["latestOpinionatedReviews"]["nodes"]:
        if review["state"] != "APPROVED":
            continue
        who = login(review["author"])
        if not review["authorCanPushToRepository"]:
            ignored.append(f"{who} (no write access)")
        elif who.lower() in contributors:
            ignored.append(f"{who} (pushed commits to it)")
        else:
            counted.append(who)
    return counted, ignored


def conflict_finding(pr: dict[str, Any]) -> Finding:
    if pr["mergeable"] == "CONFLICTING":
        return Finding(BLOCK, f"conflicts with {pr['baseRefName']}: merge or rebase it")
    if pr["mergeable"] == "UNKNOWN":
        return Finding(
            WARN, "GitHub has not worked out whether it merges cleanly yet: run again"
        )
    return Finding(OK, "no merge conflicts")


def review_findings(data: dict[str, Any], req: Requirements) -> list[Finding]:
    pr = data["pr"]
    findings = []
    counted, ignored = approvals(data, req)
    needed = req.approvals
    notes = []
    if "unattributed" in req.flags and "copilot" in login(pr["author"]).lower():
        needed += 1
        notes.append(
            "Copilot opened it, so it needs one more approval ("
            + required_by(req.flags["unattributed"])
            + ")"
        )
    if needed:
        details = [f"approved by {name_list(counted)}"] if counted else []
        if ignored:
            details.append("not counted: " + ", ".join(ignored))
        details += notes + [required_by(req.approval_sources)]
        level = OK if len(counted) >= needed else BLOCK
        findings.append(
            Finding(level, f"approvals: {len(counted)} of {needed} required", details)
        )

    requested = [
        login(review["author"])
        for review in pr["latestOpinionatedReviews"]["nodes"]
        if review["state"] == "CHANGES_REQUESTED"
        and review["authorCanPushToRepository"]
    ]
    if requested:
        level = BLOCK if req.approvals or "code_owners" in req.flags else INFO
        findings.append(
            Finding(
                level,
                "changes requested by " + name_list(requested),
                ["each must approve, or have their review dismissed"],
            )
        )

    if "last_push" in req.flags:
        # GitHub does not say who pushed, so this cannot be checked.
        findings.append(
            Finding(
                WARN,
                "not checked: approval of the latest push by someone else",
                [required_by(req.flags["last_push"])],
            )
        )
    return findings


def code_owner_finding(data: dict[str, Any], req: Requirements) -> Finding | None:
    groups, notes = owned_changes(data)
    sources = req.flags.get("code_owners")
    if not sources:
        if groups:
            owned = plural(sum(len(files) for _, files in groups), "file")
            return Finding(
                INFO, f"code owners: review requested for {owned}, not required"
            )
        return None
    if not data.get("codeowners"):
        return Finding(
            INFO, "code owners: required, but the base branch has no CODEOWNERS file"
        )

    author = login(data["pr"]["author"]).lower()
    counted, _ = approvals(data, req)
    approved = {who.lower(): who for who in counted}
    path = data["codeowners"]["path"]
    names: dict[str, str] = {}
    unreadable: set[str] = set()
    common: set[str] | None = None
    covered, missing, details = [], [], []
    for rule, files in groups:
        people = set()
        for owner in rule.owners:
            key = owner_key(owner)
            if "/" in key:
                members = data["teams"].get(key)
                if members is None:
                    unreadable.add(owner)
                    continue
                for member in members:
                    people.add(member.lower())
                    names.setdefault(member.lower(), member)
            elif "@" not in key:
                people.add(key)
                names.setdefault(key, owner.removeprefix("@"))
        approvers = [approved[person] for person in people if person in approved]
        if approvers:
            covered.append(
                f"{plural(len(files), 'file')} under {path}:{rule.line} approved by"
                f" {name_list(approvers)}"
            )
            continue
        missing += files
        eligible = people - {author}
        common = eligible if common is None else common & eligible
        details.append(f"{path}:{rule.line} {rule.pattern}")
        details += [f"  {file}" for file in files[:5]]
        if len(files) > 5:
            details.append(f"  and {len(files) - 5} more")
        owners = [
            f"{owner} (author)" if owner_key(owner) == author else owner
            for owner in rule.owners
        ]
        details.append("  owners: " + ", ".join(owners))
        details += [f"  {note}" for note in notes.get(rule.line, [])]

    if not groups:
        return Finding(
            OK, "code owners: no changed file has an owner", [required_by(sources)]
        )
    if not missing:
        return Finding(
            OK,
            "code owners: every owned file is approved",
            covered + [required_by(sources)],
        )
    if common:
        details.append(
            "one approval from any of these covers every file: "
            + name_list(names[person] for person in common)
        )
    elif common is not None:
        details.append("nobody owns every file, so each group needs its own approval")
    if unreadable:
        teams = ", ".join(sorted(unreadable))
        details.append(f"could not read who is in {teams}, who may also approve")
    return Finding(
        BLOCK,
        f"code owners: {len(missing)} of {len(data['files'])} changed files"
        " need an owner's approval",
        details + covered + [required_by(sources)],
    )


def context_name(node: dict[str, Any]) -> str:
    return node.get("name") or node.get("context") or ""


def context_state(node: dict[str, Any]) -> str:
    if "context" in node:
        return {"SUCCESS": "pass", "PENDING": "pending", "EXPECTED": "pending"}.get(
            node.get("state"), "fail"
        )
    if node.get("status") != "COMPLETED":
        return "pending"
    return "pass" if node.get("conclusion") in PASSING_CONCLUSIONS else "fail"


def context_result(node: dict[str, Any]) -> str:
    if "context" in node:
        return (node.get("state") or "unknown").lower()
    if node.get("status") != "COMPLETED":
        return (node.get("status") or "unknown").lower().replace("_", " ")
    return (node.get("conclusion") or "unknown").lower().replace("_", " ")


def latest_context(
    nodes: list[dict[str, Any]], name: str, integration_id: int | None
) -> dict[str, Any] | None:
    """The newest run of a check, which is the one GitHub holds the merge to."""
    candidates = [
        node
        for node in nodes
        if context_name(node) == name
        and (
            integration_id is None
            or "context" in node
            or ((node.get("checkSuite") or {}).get("app") or {}).get("databaseId")
            == integration_id
        )
    ]
    return max(
        candidates,
        key=lambda node: node.get("startedAt") or node.get("createdAt") or "",
        default=None,
    )


def check_findings(data: dict[str, Any], req: Requirements) -> list[Finding]:
    commits = data["pr"]["commits"]["nodes"]
    rollup = (commits[0]["commit"].get("statusCheckRollup") if commits else None) or {}
    contexts = rollup.get("contexts") or {
        "nodes": [],
        "pageInfo": {"hasNextPage": False},
    }
    nodes = [node for node in contexts["nodes"] if node]
    required = {name: dict(spec) for name, spec in req.checks.items()}
    for node in nodes:
        if node.get("isRequired") and context_name(node) not in required:
            required[context_name(node)] = {
                "integration_id": None,
                "sources": ["GitHub"],
            }

    findings = []
    passed, problems = [], []
    for name, spec in required.items():
        node = latest_context(nodes, name, spec.get("integration_id"))
        if node is None:
            problems.append(f"{name}: never reported")
        elif context_state(node) == "pass":
            passed.append(name)
        else:
            problems.append(f"{name}: {context_result(node)}")
    sources = [source for spec in required.values() for source in spec["sources"]]
    if problems:
        details = problems + ([f"passed: {', '.join(passed)}"] if passed else [])
        findings.append(
            Finding(
                BLOCK,
                f"required checks: {len(problems)} of {len(required)} not passing",
                details + [required_by(sources)],
            )
        )
    elif required:
        findings.append(Finding(OK, "required checks passed: " + ", ".join(passed)))

    failing = sorted(
        {
            context_name(node)
            for node in nodes
            if context_name(node) not in required
            and context_state(latest_context(nodes, context_name(node), None)) == "fail"
        }
    )
    if failing:
        findings.append(
            Finding(INFO, "failing, but not required: " + ", ".join(failing))
        )
    if contexts["pageInfo"]["hasNextPage"]:
        findings.append(
            Finding(WARN, "only the first 100 checks on the head commit were read")
        )
    return findings


def behind_finding(data: dict[str, Any], req: Requirements) -> Finding | None:
    behind, base = data.get("behind_by"), data["pr"]["baseRefName"]
    strict = req.flags.get("strict")
    if behind is None:
        return (
            Finding(WARN, f"could not compare the branch with {base}")
            if strict
            else None
        )
    if behind and strict:
        return Finding(
            BLOCK,
            f"{plural(behind, 'commit')} behind {base}: update the branch",
            [
                f"the required checks must pass against the latest {base}",
                required_by(strict),
            ],
        )
    if behind:
        return Finding(
            INFO, f"{plural(behind, 'commit')} behind {base}, which is allowed"
        )
    if strict:
        return Finding(OK, f"up to date with {base}")
    return None


def thread_findings(data: dict[str, Any], req: Requirements) -> list[Finding]:
    threads = data["pr"]["reviewThreads"]
    nodes = threads["nodes"]
    unresolved = [thread for thread in nodes if not thread["isResolved"]]
    sources = req.flags.get("threads")
    findings = []
    if unresolved and sources:
        paths = Counter(thread.get("path") or "(conversation)" for thread in unresolved)
        details = [
            path if count == 1 else f"{path} ({count})"
            for path, count in sorted(paths.items())
        ]
        findings.append(
            Finding(
                BLOCK,
                f"review threads: {len(unresolved)} of {len(nodes)} unresolved",
                details + [required_by(sources)],
            )
        )
    elif unresolved:
        findings.append(
            Finding(
                INFO, f"review threads: {len(unresolved)} unresolved, which is allowed"
            )
        )
    elif sources:
        findings.append(
            Finding(
                OK,
                f"review threads: all {len(nodes)} resolved"
                if nodes
                else "review threads: none",
            )
        )
    if threads["pageInfo"]["hasNextPage"]:
        findings.append(Finding(WARN, "only the first 100 review threads were read"))
    return findings


def rule_findings(data: dict[str, Any], req: Requirements) -> list[Finding]:
    """Requirements outside reviews, checks and threads."""
    base = data["pr"]["baseRefName"]
    findings = []
    if "signatures" in req.flags:
        commits = data.get("commits") or []
        unsigned = [
            commit["sha"][:7]
            for commit in commits
            if not ((commit.get("commit") or {}).get("verification") or {}).get(
                "verified"
            )
        ]
        sources = [required_by(req.flags["signatures"])]
        if unsigned:
            findings.append(
                Finding(
                    BLOCK,
                    f"signed commits: {plural(len(unsigned), 'commit')} not verified",
                    [", ".join(unsigned), *sources],
                )
            )
        else:
            findings.append(
                Finding(OK, "signed commits: every commit is verified", sources)
            )
    if "locked" in req.flags:
        findings.append(
            Finding(
                BLOCK,
                f"updates to {base} are restricted",
                [
                    "only someone who can bypass the rule can merge",
                    required_by(req.flags["locked"]),
                ],
            )
        )
    for environment, sources in req.deployments.items():
        findings.append(
            Finding(
                WARN,
                f"not checked: a successful deployment to {environment}",
                [required_by(sources)],
            )
        )
    if req.required_reviewers:
        findings.append(
            Finding(
                WARN,
                "not checked: approvals from required reviewers for matching files",
                [
                    f"team {(reviewer.get('reviewer') or {}).get('id')}:"
                    f" {reviewer.get('minimum_approvals')} approval(s) for"
                    f" {', '.join(reviewer.get('file_patterns') or [])} ({source})"
                    for source, reviewer in req.required_reviewers
                ],
            )
        )
    if req.unevaluated:
        findings.append(Finding(WARN, "not checked: " + ", ".join(req.unevaluated)))
    if "merge_queue" in req.flags:
        findings.append(Finding(INFO, "merges go through the merge queue"))
    if "linear_history" in req.flags:
        findings.append(
            Finding(INFO, "merge commits are not allowed: squash or rebase")
        )
    return findings


def request_findings(data: dict[str, Any]) -> list[Finding]:
    requests = data["pr"]["reviewRequests"]["nodes"]
    if not requests:
        return []

    def label(request: dict[str, Any]) -> str:
        reviewer = request.get("requestedReviewer") or {}
        return "@" + (reviewer.get("combinedSlug") or reviewer.get("login") or "ghost")

    findings = [
        Finding(INFO, "review requested from " + ", ".join(map(label, requests)))
    ]
    if data.get("codeowners"):
        groups, _ = owned_changes(data)
        owners = {owner_key(owner) for rule, _ in groups for owner in rule.owners}
        stale = [
            label(request)
            for request in requests
            if request["asCodeOwner"] and owner_key(label(request)) not in owners
        ]
        if stale:
            findings.append(
                Finding(
                    INFO,
                    "requested as code owners, but own none of the changed files: "
                    + ", ".join(stale),
                )
            )
    return findings


def github_finding(pr: dict[str, Any], findings: list[Finding]) -> Finding | None:
    """Flag where GitHub's own verdict disagrees with the findings."""
    blocked = any(finding.level == BLOCK for finding in findings)
    state, decision = pr["mergeStateStatus"], pr["reviewDecision"]
    if not blocked and (
        state in ("BLOCKED", "BEHIND", "DIRTY")
        or decision in ("REVIEW_REQUIRED", "CHANGES_REQUESTED")
    ):
        return Finding(
            WARN,
            f"GitHub reports merge state {state} and review decision"
            f" {decision or 'NONE'}, but nothing checked here explains it:"
            " see the merge box",
        )
    if blocked and state in ("CLEAN", "HAS_HOOKS", "UNSTABLE"):
        return Finding(WARN, f"GitHub reports {state}: the findings above may be wrong")
    return None


def diagnose(data: dict[str, Any]) -> list[Finding]:
    pr = data["pr"]
    if pr["state"] == "MERGED":
        return [Finding(INFO, "already merged")]
    if pr["state"] == "CLOSED":
        return [Finding(BLOCK, "closed: reopen it first")]

    req = build_requirements(active_rules(data))
    findings: list[Finding | None] = []
    if pr["isDraft"]:
        findings.append(Finding(BLOCK, "draft: mark it ready for review"))
    findings.append(conflict_finding(pr))
    findings += review_findings(data, req)
    findings.append(code_owner_finding(data, req))
    findings += check_findings(data, req)
    findings.append(behind_finding(data, req))
    findings += thread_findings(data, req)
    findings += rule_findings(data, req)
    if pr["changedFiles"] > len(data["files"]):
        read = f"{len(data['files'])} of {pr['changedFiles']}"
        findings.append(Finding(WARN, f"only {read} changed files were read"))
    findings += request_findings(data)
    if pr.get("viewerCanMergeAsAdmin"):
        findings.append(
            Finding(INFO, "you can merge as an administrator, bypassing these")
        )
    found = [finding for finding in findings if finding]
    disagreement = github_finding(pr, found)
    if disagreement:
        found.append(disagreement)
    return sorted(found, key=lambda finding: LEVELS.index(finding.level))


def describe_rules(rules: list[dict[str, Any]]) -> str:
    parts = []
    for rule in rules:
        kind, params = rule["type"], rule.get("parameters") or {}
        if kind in IGNORED_RULES:
            continue
        if kind == "pull_request":
            count = params.get("required_approving_review_count") or 0
            bits = [plural(count, "approval")] if count else []
            for param, text in (
                ("require_code_owner_review", "code owner review"),
                ("require_last_push_approval", "latest push approved"),
                ("required_review_thread_resolution", "threads resolved"),
                ("dismiss_stale_reviews_on_push", "stale approvals dismissed"),
            ):
                if params.get(param):
                    bits.append(text)
            parts.append(", ".join(bits) or "a pull request")
        elif kind == "required_status_checks":
            names = [
                check["context"] for check in params.get("required_status_checks") or []
            ]
            if names:
                strict = (
                    " on the latest base"
                    if params.get("strict_required_status_checks_policy")
                    else ""
                )
                parts.append(f"checks {', '.join(names)}{strict}")
        else:
            parts.append(RULE_LABELS.get(kind, kind.replace("_", " ")))
    return "; ".join(parts)


def rule_lines(data: dict[str, Any]) -> list[str]:
    lines = []
    grouped: dict[Any, list[dict[str, Any]]] = {}
    for rule in data["rules"]:
        grouped.setdefault(rule.get("ruleset_id"), []).append(rule)
    for ruleset_id, rules in grouped.items():
        text = describe_rules(rules)
        if not text:
            continue
        ruleset = data["rulesets"].get(ruleset_id) or {}
        bypass = (
            "; you can bypass it"
            if ruleset.get("current_user_can_bypass") in CAN_BYPASS
            else ""
        )
        lines.append(
            f'  active    ruleset "{ruleset.get("name", ruleset_id)}"'
            f" ({rules[0].get('ruleset_source')}): {text}{bypass}"
        )
    protection = data["protection"]
    if protection:
        text = describe_rules(protection_rules(protection, data["protection_full"]))
        if not data["protection_full"]:
            note = " (as it applies to you: reading the whole rule needs admin access)"
        elif protection.get("isAdminEnforced"):
            note = ""
        else:
            note = "; admins are exempt"
        lines.append(
            f'  active    branch protection "{protection.get("pattern")}":'
            f" {text or 'nothing that affects merging'}{note}"
        )
    base, default_branch = data["pr"]["baseRefName"], data.get("default_branch")
    for ruleset in data["rulesets"].values():
        if ruleset.get("enforcement") != "evaluate" or not ruleset_targets(
            ruleset, base, default_branch
        ):
            continue
        text = describe_rules(ruleset.get("rules") or [])
        if text:
            name, source = ruleset.get("name"), ruleset.get("source")
            lines.append(
                f'  evaluate  ruleset "{name}" ({source}):'
                f" {text} (reported, not enforced)"
            )
    return lines or ["  none"]


def render(data: dict[str, Any], findings: list[Finding]) -> str:
    pr = data["pr"]
    lines = [f"{data['repo']}#{pr['number']}: {pr['title']}", pr["url"]]
    if pr["state"] == "OPEN":
        lines += [
            f"{pr['headRefName']} ({pr['headRefOid'][:7]}) into {pr['baseRefName']},"
            f" opened by {login(pr['author'])}",
            f"GitHub reports merge state {pr['mergeStateStatus']}, review decision"
            f" {pr['reviewDecision'] or 'NONE'}, mergeable {pr['mergeable']}",
            "",
            f"Rules on {pr['baseRefName']}:",
            *rule_lines(data),
        ]
    lines += ["", "Requirements:"]
    for finding in findings:
        lines.append(f"  {SYMBOLS[finding.level]} {finding.summary}")
        lines += [f"      {detail}" for detail in finding.details]
    blockers = sum(finding.level == BLOCK for finding in findings)
    lines.append("")
    if blockers:
        lines.append(f"Blocked: {plural(blockers, 'requirement')} not met.")
    else:
        lines.append("Nothing checked here blocks the merge.")
    return "\n".join(lines)


def report(gh: Gh, repo: str, number: int) -> tuple[str, int]:
    """The report's text, and 1 when something blocks the merge."""
    data = collect(gh, repo, number)
    findings = diagnose(data)
    return render(data, findings), int(
        any(finding.level == BLOCK for finding in findings)
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="github-pr-blockers",
        description=__doc__.splitlines()[0],
        epilog="Exits 1 when something blocks the merge,"
        " 2 when the pull request cannot be read.",
    )
    parser.add_argument(
        "pr",
        nargs="?",
        help="number, URL or OWNER/REPO#NUMBER"
        " (default: the current branch's pull request)",
    )
    parser.add_argument("-R", "--repo", help="[HOST/]OWNER/REPO the number belongs to")
    args = parser.parse_args(argv)
    try:
        host, repo, number = resolve_pr(Gh(), args.pr, args.repo)
        text, status = report(Gh(host), repo, number)
    except (GhError, ValueError) as error:
        print(f"github-pr-blockers: {error}", file=sys.stderr)
        return 2
    print(text)
    return status


if __name__ == "__main__":
    sys.exit(main())
