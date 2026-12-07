import copy
import importlib.util
import re
import sys
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("github-pr-blockers.py")
spec = importlib.util.spec_from_file_location("github_pr_blockers", SCRIPT)
blockers = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = blockers
spec.loader.exec_module(blockers)

REPO = "emed-labs/population-health"
BASE = "bf658d29ac542c5eebcd94de8972183c98808629"
HEAD = "42fa29967fc29ee2b179c661f002096c4b36e19e"

CODEOWNERS = """\
# Code owners.
/.github/                                      @emed-labs/cloud-platform
/apps/astro-clinical-ui/                       @earnshawn @ajausti1 @emed-labs/astro-clinical-safety @emed-labs/astro-maintainers
/apps/astro-clinical/                          @earnshawn @ajausti1 @emed-labs/astro-clinical-safety @emed-labs/astro-prod-maintainers
/apps/astro-clinical/delivery/test-catalogue/  @earnshawn @ajausti1 @emed-labs/astro-clinical-safety @frances3006 @emed-labs/qa
"""

FILES = [
    "apps/astro-clinical-ui/test/clinical-portal/sign.test.tsx",
    "apps/astro-clinical/delivery/QA_MANUAL_RESIDUE.md",
    "apps/astro-clinical/delivery/test-catalogue/CONTRACT_TESTING.md",
    "apps/astro-clinical/delivery/test-catalogue/M1.md",
    "apps/astro-clinical/delivery/test-catalogue/README.md",
]


def check_run(
    name, conclusion="SUCCESS", status="COMPLETED", started="2026-12-07T17:42:15Z"
):
    return {
        "name": name,
        "status": status,
        "conclusion": conclusion,
        "startedAt": started,
        "isRequired": False,
        "checkSuite": {"app": {"databaseId": 15368}},
    }


def members(*logins):
    return [{"login": login} for login in logins]


def scenario():
    """PR #1359 as it stood when it was first diagnosed."""
    pull_request = {
        "number": 1359,
        "title": "[STEP-14388] Clinical Portal: the M1 test catalogue, for QA review",
        "url": f"https://github.com/{REPO}/pull/1359",
        "state": "OPEN",
        "isDraft": False,
        "changedFiles": 5,
        "author": {"login": "earnshawn"},
        "mergeable": "MERGEABLE",
        "mergeStateStatus": "BLOCKED",
        "reviewDecision": "REVIEW_REQUIRED",
        "viewerCanMergeAsAdmin": False,
        "baseRefName": "main",
        "headRefName": "nick/STEP-14388-m1-catalogue",
        "headRefOid": HEAD,
        "baseRef": {"target": {"oid": BASE}, "refUpdateRule": None},
        "latestOpinionatedReviews": {
            "nodes": [
                {
                    "state": "APPROVED",
                    "authorCanPushToRepository": True,
                    "author": {"login": "williamataguirre"},
                }
            ]
        },
        "reviewRequests": {
            "nodes": [
                {"asCodeOwner": True, "requestedReviewer": {"login": "ajausti1"}},
                {
                    "asCodeOwner": True,
                    "requestedReviewer": {
                        "combinedSlug": "emed-labs/astro-maintainers"
                    },
                },
                {
                    "asCodeOwner": True,
                    "requestedReviewer": {"combinedSlug": "emed-labs/cloud-platform"},
                },
            ]
        },
        "reviewThreads": {
            "pageInfo": {"hasNextPage": False},
            "nodes": [{"isResolved": True, "path": FILES[3]}] * 7,
        },
        "commits": {
            "nodes": [
                {
                    "commit": {
                        "statusCheckRollup": {
                            "contexts": {
                                "pageInfo": {"hasNextPage": False},
                                "nodes": [
                                    {**check_run("Checks"), "isRequired": True},
                                    check_run(
                                        "Astro review verdict",
                                        conclusion="CANCELLED",
                                        started="2026-12-07T18:05:57Z",
                                    ),
                                    check_run(
                                        "Astro review verdict",
                                        started="2026-12-07T18:06:32Z",
                                    ),
                                    {
                                        "context": "Scalr infra-plan",
                                        "state": "SUCCESS",
                                        "createdAt": "2026-12-07T17:43:17Z",
                                        "isRequired": True,
                                    },
                                ],
                            }
                        },
                    }
                }
            ]
        },
    }
    protection = {
        "pattern": "main",
        "isAdminEnforced": False,
        "lockBranch": False,
        "requiresApprovingReviews": True,
        "requiredApprovingReviewCount": 1,
        "requiresCodeOwnerReviews": True,
        "dismissesStaleReviews": True,
        "requireLastPushApproval": False,
        "requiresConversationResolution": True,
        "requiresStatusChecks": True,
        "requiresStrictStatusChecks": False,
        "requiredStatusChecks": [],
        "requiresCommitSignatures": False,
        "requiresLinearHistory": False,
        "requiresDeployments": False,
        "requiredDeploymentEnvironments": [],
    }
    graphql = {
        "PullRequest": {
            "repository": {
                "defaultBranchRef": {"name": "main"},
                "pullRequest": pull_request,
            }
        },
        "BranchProtection": {
            "repository": {
                "pullRequest": {"baseRef": {"branchProtectionRule": protection}}
            }
        },
    }
    org_ruleset = {"ruleset_id": 20790476, "ruleset_source": "emed-labs"}
    rest = {
        f"repos/{REPO}/rules/branches/main?per_page=100": [
            {"type": "deletion", **org_ruleset},
            {"type": "license_compliance_scanning", **org_ruleset},
            {
                "type": "pull_request",
                **org_ruleset,
                "parameters": {
                    "required_approving_review_count": 1,
                    "require_code_owner_review": False,
                    "require_extra_approval_for_unattributed_changes": True,
                    "required_review_thread_resolution": False,
                },
            },
            {
                "type": "required_status_checks",
                **org_ruleset,
                "parameters": {
                    "required_status_checks": [
                        {"context": "Scalr infra-plan"},
                        {"context": "Checks"},
                    ],
                    "strict_required_status_checks_policy": True,
                },
            },
            {
                "type": "repository_delete",
                "ruleset_id": 5439500,
                "ruleset_source": "emed-labs",
            },
        ],
        f"repos/{REPO}/rulesets?includes_parents=true&per_page=100": [
            {"id": 20790476, "target": "branch", "enforcement": "active"},
            {"id": 5439500, "target": "repository", "enforcement": "active"},
            {"id": 24327726, "target": "branch", "enforcement": "evaluate"},
        ],
        f"repos/{REPO}/rulesets/20790476": {
            "id": 20790476,
            "name": "Production App PR Reqs",
            "enforcement": "active",
            "source": "emed-labs",
            "current_user_can_bypass": "never",
        },
        f"repos/{REPO}/rulesets/24327726": {
            "id": 24327726,
            "name": "Default branch",
            "enforcement": "evaluate",
            "source": REPO,
            "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
            "rules": [
                {
                    "type": "pull_request",
                    "parameters": {
                        "required_approving_review_count": 1,
                        "require_code_owner_review": True,
                    },
                }
            ],
        },
        f"repos/{REPO}/pulls/1359/files?per_page=100": [
            {"filename": file} for file in FILES
        ],
        f"repos/{REPO}/compare/{BASE}...{HEAD}?per_page=1": 6,
        f"repos/{REPO}/contents/.github/CODEOWNERS?ref=main": CODEOWNERS,
        f"repos/{REPO}/codeowners/errors?ref=main": {"errors": []},
        "orgs/emed-labs/teams/astro-clinical-safety/members?per_page=100": members(
            "cshirley", "ajausti1", "earnshawn"
        ),
        "orgs/emed-labs/teams/astro-maintainers/members?per_page=100": members(
            "LukeCarrier", "cshirley", "ajausti1", "frances3006", "earnshawn"
        ),
        "orgs/emed-labs/teams/astro-prod-maintainers/members?per_page=100": members(
            "LukeCarrier", "cshirley", "ajausti1", "earnshawn"
        ),
        "orgs/emed-labs/teams/qa/members?per_page=100": members(
            "williamataguirre", "chanatan-emed"
        ),
    }
    return rest, graphql


class FakeGh:
    """Serves REST responses by path and GraphQL responses by operation name."""

    def __init__(self, rest, graphql):
        self.rest_responses = rest
        self.graphql_responses = graphql
        self.calls = []

    def rest(self, path, *, paginate=False, raw=False, jq=None):
        self.calls.append(path)
        if path not in self.rest_responses:
            raise blockers.GhError(f"gh: Not Found (HTTP 404): {path}")
        return copy.deepcopy(self.rest_responses[path])

    def graphql(self, query, **variables):
        response = self.graphql_responses[re.search(r"query (\w+)", query)[1]]
        if isinstance(response, Exception):
            raise response
        return copy.deepcopy(response)


def pull_request(graphql):
    return graphql["PullRequest"]["repository"]["pullRequest"]


def contexts(graphql):
    return pull_request(graphql)["commits"]["nodes"][0]["commit"]["statusCheckRollup"][
        "contexts"
    ]["nodes"]


def run(rest, graphql):
    fake = FakeGh(rest, graphql)
    text, status = blockers.report(fake, REPO, 1359)
    return text, status, fake


class ReportTests(unittest.TestCase):
    def test_pr_1359(self):
        text, status, fake = run(*scenario())
        self.assertEqual(status, 1)
        self.assertIn(
            "✗ code owners: 2 of 5 changed files need an owner's approval", text
        )
        self.assertIn(".github/CODEOWNERS:3 /apps/astro-clinical-ui/", text)
        self.assertIn(".github/CODEOWNERS:4 /apps/astro-clinical/", text)
        self.assertNotIn(".github/CODEOWNERS:5 /apps", text)
        self.assertIn(
            "one approval from any of these covers every file:"
            " ajausti1, cshirley, LukeCarrier",
            text,
        )
        self.assertIn(
            "3 files under .github/CODEOWNERS:5 approved by williamataguirre", text
        )
        self.assertIn("owners: @earnshawn (author), @ajausti1", text)
        self.assertIn("✗ 6 commits behind main: update the branch", text)
        self.assertIn("✓ approvals: 1 of 1 required", text)
        self.assertIn("✓ required checks passed: Scalr infra-plan, Checks", text)
        self.assertIn("✓ review threads: all 7 resolved", text)
        self.assertIn("! not checked: license_compliance_scanning", text)
        self.assertIn(
            "requested as code owners, but own none of the changed files:"
            " @emed-labs/cloud-platform",
            text,
        )
        self.assertIn(
            'active    branch protection "main": 1 approval, code owner review', text
        )
        self.assertIn('evaluate  ruleset "Default branch"', text)
        self.assertNotIn("eMed Standard Policy", text)
        self.assertNotIn("failing, but not required", text)
        self.assertIn("Blocked: 2 requirements not met.", text)
        self.assertNotIn(
            "orgs/emed-labs/teams/cloud-platform/members?per_page=100", fake.calls
        )

    def test_owner_approval_clears_code_owners(self):
        rest, graphql = scenario()
        rest[f"repos/{REPO}/compare/{BASE}...{HEAD}?per_page=1"] = 0
        pull_request(graphql)["latestOpinionatedReviews"]["nodes"].append(
            {
                "state": "APPROVED",
                "authorCanPushToRepository": True,
                "author": {"login": "cshirley"},
            }
        )
        pull_request(graphql)["mergeStateStatus"] = "CLEAN"
        pull_request(graphql)["reviewDecision"] = "APPROVED"
        text, status, _ = run(rest, graphql)
        self.assertEqual(status, 0)
        self.assertIn("✓ code owners: every owned file is approved", text)
        self.assertIn("Nothing checked here blocks the merge.", text)

    def test_required_checks_failing_pending_and_missing(self):
        rest, graphql = scenario()
        rest[f"repos/{REPO}/rules/branches/main?per_page=100"][3]["parameters"][
            "required_status_checks"
        ].append({"context": "Build"})
        nodes = contexts(graphql)
        nodes[0]["conclusion"] = "FAILURE"
        nodes[3]["state"] = "PENDING"
        text, status, _ = run(rest, graphql)
        self.assertEqual(status, 1)
        self.assertIn("✗ required checks: 3 of 3 not passing", text)
        self.assertIn("Checks: failure", text)
        self.assertIn("Scalr infra-plan: pending", text)
        self.assertIn("Build: never reported", text)

    def test_unapproved_unresolved_and_changes_requested(self):
        rest, graphql = scenario()
        pr = pull_request(graphql)
        pr["latestOpinionatedReviews"]["nodes"] = [
            {
                "state": "APPROVED",
                "authorCanPushToRepository": False,
                "author": {"login": "outsider"},
            },
            {
                "state": "CHANGES_REQUESTED",
                "authorCanPushToRepository": True,
                "author": {"login": "ajausti1"},
            },
        ]
        pr["reviewThreads"]["nodes"] = [{"isResolved": False, "path": FILES[0]}] * 2
        text, _, _ = run(rest, graphql)
        self.assertIn("✗ approvals: 0 of 1 required", text)
        self.assertIn("not counted: outsider (no write access)", text)
        self.assertIn("✗ changes requested by ajausti1", text)
        self.assertIn("✗ review threads: 2 of 2 unresolved", text)
        self.assertIn(f"{FILES[0]} (2)", text)

    def test_draft_and_conflicts(self):
        rest, graphql = scenario()
        pull_request(graphql)["isDraft"] = True
        pull_request(graphql)["mergeable"] = "CONFLICTING"
        text, _, _ = run(rest, graphql)
        self.assertIn("✗ draft: mark it ready for review", text)
        self.assertIn("✗ conflicts with main: merge or rebase it", text)

    def test_unreadable_branch_protection_falls_back_to_what_applies_to_the_viewer(
        self,
    ):
        rest, graphql = scenario()
        graphql["BranchProtection"] = blockers.GhError(
            "GraphQL: Resource not accessible"
        )
        pull_request(graphql)["baseRef"]["refUpdateRule"] = {
            "pattern": "main",
            "requiredApprovingReviewCount": 1,
            "requiresCodeOwnerReviews": True,
            "requiresConversationResolution": False,
            "requiredStatusCheckContexts": [],
            "requiresSignatures": False,
            "requiresLinearHistory": False,
        }
        text, _, _ = run(rest, graphql)
        self.assertIn("as it applies to you", text)
        self.assertIn(
            "✗ code owners: 2 of 5 changed files need an owner's approval", text
        )

    def test_merged(self):
        rest, graphql = scenario()
        pull_request(graphql)["state"] = "MERGED"
        text, status, fake = run(rest, graphql)
        self.assertEqual(status, 0)
        self.assertIn("· already merged", text)
        self.assertEqual(fake.calls, [])


class CodeownersTests(unittest.TestCase):
    def test_patterns(self):
        for pattern, path, expected in [
            ("*", "README.md", True),
            ("*", "a/b/c.txt", True),
            ("*.js", "src/app.js", True),
            ("*.js", "src/app.jsx", False),
            ("/build/logs/", "build/logs/2026/out.log", True),
            ("/build/logs/", "src/build/logs/out.log", False),
            ("docs/*", "docs/getting-started.md", True),
            ("docs/*", "docs/build-app/troubleshooting.md", False),
            ("docs/*", "src/docs/a.md", False),
            ("apps/", "src/apps/x.txt", True),
            ("apps/", "apps", False),
            ("**/logs", "a/b/logs", True),
            ("**/logs", "logs/x", True),
            ("/apps/github", "apps/github", True),
            ("/apps/github", "apps/github/x.rb", True),
            ("/apps/github", "apps/githubber/x.rb", False),
            ("abc/**", "abc/x/y", True),
            ("abc/**", "abc", False),
            ("a/**/b", "a/b", True),
            ("a/**/b", "a/x/y/b", True),
            ("README.md", "docs/README.md", True),
            ("/README.md", "docs/README.md", False),
            ("\\#notes", "#notes", True),
            ("/Docs/", "docs/a.md", False),
        ]:
            with self.subTest(pattern=pattern, path=path):
                matched = blockers.pattern_regex(pattern).fullmatch(path) is not None
                self.assertEqual(matched, expected)

    def test_last_match_wins_and_an_ownerless_line_clears_owners(self):
        rules, _ = blockers.parse_codeowners(
            "# comment\n*  @org/everyone\n/apps/ @alice # inline\n/apps/github\n"
        )
        self.assertEqual(
            blockers.owning_rule("README.md", rules).owners, ["@org/everyone"]
        )
        self.assertEqual(
            blockers.owning_rule("apps/web/x.rb", rules).owners, ["@alice"]
        )
        self.assertEqual(blockers.owning_rule("apps/github/x.rb", rules).owners, [])

    def test_owners_and_lines_github_reports_as_invalid_are_left_out(self):
        rules, notes = blockers.parse_codeowners(
            "/apps/ @ghost @alice\n***/x @bob\n",
            [
                {
                    "line": 1,
                    "column": 8,
                    "kind": "Unknown owner",
                    "source": "/apps/ @ghost @alice",
                },
                {
                    "line": 2,
                    "column": 1,
                    "kind": "Invalid pattern",
                    "source": "***/x @bob",
                },
            ],
        )
        self.assertEqual([rule.owners for rule in rules], [["@alice"]])
        self.assertEqual(notes[1], ["@ghost is ignored: Unknown owner"])


class RuleTests(unittest.TestCase):
    def test_the_strictest_requirement_wins(self):
        rules = blockers.protection_rules(
            scenario()[1]["BranchProtection"]["repository"]["pullRequest"]["baseRef"][
                "branchProtectionRule"
            ],
            True,
        )
        rules.append(
            {
                "type": "pull_request",
                "parameters": {"required_approving_review_count": 2},
                "source": 'ruleset "Two"',
            }
        )
        rules.append(
            {
                "type": "required_status_checks",
                "parameters": {
                    "required_status_checks": [{"context": "Build"}],
                    "strict_required_status_checks_policy": True,
                },
                "source": 'ruleset "Two"',
            }
        )
        req = blockers.build_requirements(rules)
        self.assertEqual((req.approvals, req.approval_sources), (2, ['ruleset "Two"']))
        self.assertEqual(req.flags["code_owners"], ["branch protection"])
        self.assertEqual(req.flags["threads"], ["branch protection"])
        self.assertEqual(req.flags["strict"], ['ruleset "Two"'])
        self.assertEqual(list(req.checks), ["Build"])

    def test_ruleset_targets(self):
        ruleset = {
            "conditions": {
                "ref_name": {"include": ["refs/heads/release/**"], "exclude": []}
            }
        }
        self.assertTrue(blockers.ruleset_targets(ruleset, "release/1.0/rc", "main"))
        self.assertFalse(blockers.ruleset_targets(ruleset, "main", "main"))
        default = {
            "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}}
        }
        self.assertTrue(blockers.ruleset_targets(default, "main", "main"))
        self.assertFalse(blockers.ruleset_targets(default, "develop", "main"))


class PrRefTests(unittest.TestCase):
    def test_parse(self):
        for ref, expected in [
            ("https://github.com/o/r/pull/1359/changes", (None, "o/r", 1359)),
            ("https://ghe.example.com/o/r/pull/7", ("ghe.example.com", "o/r", 7)),
            ("o/r#12", (None, "o/r", 12)),
            ("#12", (None, None, 12)),
            ("12", (None, None, 12)),
        ]:
            with self.subTest(ref=ref):
                self.assertEqual(blockers.parse_pr_ref(ref), expected)

    def test_rejects_other_references(self):
        for ref in ("o/r12", "https://github.com/o/r/issues/12", "main"):
            with self.subTest(ref=ref), self.assertRaises(ValueError):
                blockers.parse_pr_ref(ref)


if __name__ == "__main__":
    unittest.main()
