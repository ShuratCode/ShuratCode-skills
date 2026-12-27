#!/usr/bin/env python3
import os
import re
import sys

LARGE_CHANGE = 500
BODY_THRESHOLD = 3

NOT_SHIPPED = re.compile(
    r"(^|/)(tests?|__tests__|specs?|e2e|fixtures?|testdata|__snapshots__|docs?|\.lattice)/"
    r"|(^|/)(test_[^/]*|conftest)\.py$"
    r"|[._-](test|spec)s?\.(py|go|rb|[cm]?[jt]sx?)$"
    r"|\.(md|mdx|rst|snap|svg|lock)$"
    r"|(^|/)(package-lock\.json|pnpm-lock\.yaml|go\.sum)$",
    re.I,
)
ALWAYS_SHIPPED = re.compile(
    r"(^|/)\.github/(workflows|actions)/|\.(tf|tfvars)$"
    r"|(^|/)(SKILL|CLAUDE|AGENTS)\.md$|(^|/)(skills|commands|agents)/.*\.mdx?$",
    re.I,
)
IAC = re.compile(
    r"(^|/)\.github/(workflows|actions)/|(^|[/.])Dockerfile|\.(tf|tfvars)$"
    r"|(^|/)(terraform|[^/]*cdk|iac|helm|k8s)/|(^|/)cdk[^/]*\.(json|py|ts)$",
    re.I,
)
SENSITIVE_PATH = re.compile(
    r"(^|/|[_.-])(auth|authn|authz|authenticat\w*|authoriz\w*|login|oauth|oidc|saml|jwt|passwords?"
    r"|permissions?|secrets?|credentials?|payments?|billing|stripe|refunds?)(?=$|/|[_.-])"
    r"|(service|access|api|auth|operator|refresh|session)[_-]?tokens?(?=$|/|[_.-])"
    r"|(^|/)(migrations?|alembic/versions)/",
    re.I,
)
SENSITIVE_BODY = re.compile(
    r"authenticat|authoriz|oauth|oidc|jwt|passw(or)?d|credential|permission|secret"
    r"|(service|access|api|auth|bearer|operator|refresh|session|csrf|client)[_-]?token"
    r"|payment|billing|stripe|refund|deserializ|pickle\.loads?|yaml\.load\(|\beval\(|shell\s*=\s*True"
    r"|dangerouslySetInnerHTML|\b(drop|alter)\s+table\b|\bgrant\s+\w+.*\bto\b|verify\s*=\s*False",
    re.I,
)


CAMEL_BOUNDARY = re.compile(r"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])")


def is_shipped(path):
    return bool(ALWAYS_SHIPPED.search(path)) or not NOT_SHIPPED.search(path)


def is_sensitive_path(path):
    return bool(SENSITIVE_PATH.search(CAMEL_BOUNDARY.sub("_", path)))


def changes(patch):
    path, in_hunk = "", False
    for line in patch:
        if line.startswith("diff --git "):
            path, in_hunk = line.rstrip("\n").replace('"', "").split(" b/", 1)[-1], False
            yield path, None
        elif not in_hunk and line.startswith("rename from "):
            yield line[len("rename from "):].rstrip("\n").strip('"'), None
        elif line.startswith("@@"):
            in_hunk = True
        elif in_hunk and line[:1] in ("+", "-"):
            yield path, line[1:]


def main(patch_path):
    paths, lines, body_hits, recognized = set(), 0, 0, False
    with open(patch_path, errors="replace", newline="\n") as patch:
        for path, text in changes(patch):
            recognized = True
            if not is_shipped(path):
                continue
            if text is None:
                paths.add(path)
                continue
            lines += 1
            body_hits += bool(SENSITIVE_BODY.search(text))
    if not recognized and os.path.getsize(patch_path) > 0:
        sys.exit("fr-risk: unrecognized patch format")

    path_hits = sum(is_sensitive_path(p) for p in paths)
    iac_hits = sum(bool(IAC.search(p)) for p in paths)
    fired = {
        "path": path_hits > 0,
        "iac": iac_hits > 0,
        "body": body_hits > BODY_THRESHOLD,
        "size": lines > LARGE_CHANGE,
    }
    reasons = [name for name, hit in fired.items() if hit]
    print(f"RISK={'high' if reasons else 'normal'}")
    print(f"RISK_REASON={','.join(reasons) or 'none'}")
    print(f"PATH_HITS={path_hits}")
    print(f"BODY_HITS={body_hits}")
    print(f"IAC_HITS={iac_hits}")
    print(f"SHIPPED_LINES={lines}")


main(sys.argv[1])
