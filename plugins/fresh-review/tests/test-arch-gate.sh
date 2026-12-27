#!/usr/bin/env bash

set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS="$HERE/../scripts"
PASS=0; FAIL=0
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

ok()  { printf '  ok   %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL %s\n       want %s / got %s\n' "$1" "$2" "$3"; FAIL=$((FAIL + 1)); }
key() { printf '%s\n' "$1" | grep "^$2:" | head -1 | sed "s/^$2: //"; }
want() {
  local got; got="$(key "$1" "$2")"
  [ "$got" = "$3" ] && ok "$4 — $2=$3" || bad "$4" "$2=$3" "$2=$got"
}

G() { git -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }

gate() {
  local dir="$TMP/run-$1"; mkdir -p "$dir"
  printf '%s\n' "${@:2}" > "$dir/state.env"
  bash "$SCRIPTS/fr-arch-gate.sh" "$dir"
}

printf '\n\033[1mfresh-review architecture gate\033[0m\n'

OUT="$(gate undecided "ARCH_APPROVED='0'")"
want "$OUT" ARCH_GATE closed "no gate outcome recorded"
want "$OUT" REASON not_decided "no gate outcome recorded"

OUT="$(gate pending "ARCH_APPROVED='0'" "ARCH_GATE='pending'")"
want "$OUT" ARCH_GATE closed "gate pending"

OUT="$(gate rejected "ARCH_APPROVED='0'" "ARCH_GATE='rejected'")"
want "$OUT" ARCH_GATE closed "gate rejected"

OUT="$(gate bogus "ARCH_APPROVED='0'" "ARCH_GATE='yes please'")"
want "$OUT" ARCH_GATE closed "unknown gate value"

OUT="$(gate approved "ARCH_APPROVED='0'" "ARCH_GATE='approved'")"
want "$OUT" ARCH_GATE open "gate approved"

OUT="$(gate carried "ARCH_APPROVED='0'" "ARCH_GATE='carried'")"
want "$OUT" ARCH_GATE open "approval carried from the last review"
want "$OUT" REASON approved_at_last_review "approval carried from the last review"

OUT="$(gate auto "ARCH_APPROVED='0'" "ARCH_GATE='auto'")"
want "$OUT" ARCH_GATE open "low tier runs on its own"
want "$OUT" REASON no_architecture_change "low tier runs on its own"

OUT="$(gate shown "ARCH_APPROVED='0'" "ARCH_GATE='shown'")"
want "$OUT" ARCH_GATE open "medium tier shows the brief and goes on"
want "$OUT" REASON brief_shown "medium tier shows the brief and goes on"

OUT="$(gate flagrejected "ARCH_APPROVED='1'" "ARCH_GATE='rejected'")"
want "$OUT" ARCH_GATE closed "a rejected design stays closed even with --understood"

OUT="$(gate failed "ARCH_APPROVED='0'" "ARCH_GATE='failed'")"
want "$OUT" ARCH_GATE open "detector failed"

OUT="$(gate flag "ARCH_APPROVED='1'")"
want "$OUT" ARCH_GATE open "--arch-approved"
want "$OUT" REASON approved_at_invocation "--arch-approved"

OUT="$(gate oldtrivial "ARCH_APPROVED='0'" "ARCH_GATE='trivial'")"
want "$OUT" ARCH_GATE closed "a gate value from the old understanding check is not an approval"

pre() { # flags...
  local repo="$TMP/pre-$1"; mkdir -p "$repo"; shift
  G -C "$repo" init -q -b main
  printf 'a\n' > "$repo/a.txt"; G -C "$repo" add -A; G -C "$repo" commit -q -m base
  printf 'b\n' >> "$repo/a.txt"
  (cd "$repo" && bash "$SCRIPTS/fr-preflight.sh" "$@")
}

OUT="$(pre understood --understood)"
want "$OUT" ARCH_APPROVED 1 "--understood skips the stop"
OUT="$(pre legacyflag --arch-approved)"
want "$OUT" ARCH_APPROVED 1 "--arch-approved still works"
OUT="$(pre plain)"
want "$OUT" ARCH_APPROVED 0 "approval is off by default"

R1="$(cd "$TMP/pre-plain" && bash "$SCRIPTS/fr-preflight.sh" | grep '^RUN_DIR:')"
R2="$(cd "$TMP/pre-plain" && bash "$SCRIPTS/fr-preflight.sh" | grep '^RUN_DIR:')"
[ -n "$R1" ] && [ "$R1" != "$R2" ] && ok "two runs in the same second get their own run directory" \
  || bad "run dir collision" "two different dirs" "$R1 / $R2"

OUT="$(gate legacy "RUN_DIR='x'")"
want "$OUT" ARCH_GATE closed "state.env without gate keys"

packet() {
  local repo="$TMP/repo-$1" dir="$TMP/pk-$1"
  mkdir -p "$repo" "$dir/packet"
  G -C "$repo" init -q -b main
  printf 'a\n' > "$repo/base.txt"; G -C "$repo" add -A; G -C "$repo" commit -q -m base
  printf 'x\n' > "$repo/$2"; G -C "$repo" add -A
  printf '%s\n' "REVIEW_SCOPE='branch'" "CHECKPOINT='skipped'" "CHECKPOINT_SHA='x'" \
    "DIFF_CMD='git diff --cached'" "BASE='main'" "DIFF_BASE='x'" "SOURCE_ROOT='$repo'" \
    "CODEX_REQUESTED='$3'" "CODEX_REASON='$4'" > "$dir/state.env"
  (cd "$repo" && bash "$SCRIPTS/fr-packet.sh" "$dir")
}

OUT="$(packet high auth.py 0 none)"
want "$OUT" RISK high "auth path"
want "$OUT" CODEX_REQUESTED 1 "high risk forces Codex"
want "$OUT" CODEX_REASON risk "high risk forces Codex"

OUT="$(packet normal notes.txt 0 none)"
want "$OUT" RISK normal "plain file"
want "$OUT" CODEX_REQUESTED 0 "normal risk leaves Codex off"

OUT="$(packet asked auth.py 1 asked)"
want "$OUT" CODEX_REASON asked "asked and high risk keeps the user's reason"

risk_of() { # name path generator
  local patch="$TMP/risk-$1.patch"
  { printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1 +1,9 @@\n' "$2" "$2" "$2" "$2"; eval "$3"; } > "$patch"
  python3 "$SCRIPTS/fr-risk.py" "$patch" | tr '=' ' ' | sed 's/ /: /'
}
rep() { local i; for i in $(seq "$1"); do printf '%s\n' "$2"; done; }

want "$(risk_of spark src/job.py 'rep 9 "+spark_session = schema.token_analysis"')" RISK normal "ordinary session, schema and token words"
want "$(risk_of ctx src/job.py 'rep 9 " password = 1"')" RISK normal "unchanged context lines do not count"
want "$(risk_of tests tests/test_auth.py 'rep 900 "+password = 1"')" RISK normal "tests do not count"
want "$(risk_of docs docs/auth.md 'rep 900 "+password"')" RISK normal "docs do not count"
want "$(risk_of body src/job.py 'rep 4 "+password = 1"')" RISK_REASON body "sensitive changed lines"
want "$(risk_of few src/job.py 'rep 3 "+password = 1"')" RISK normal "three sensitive lines stay under the limit"
want "$(risk_of size src/job.py 'rep 501 "+x = 1"')" RISK_REASON size "a large change"
want "$(risk_of under src/job.py 'rep 500 "+x = 1"')" RISK normal "500 lines is not large"
want "$(risk_of mig db/migrations/0001_users.sql 'rep 1 "+select 1;"')" RISK_REASON path "a migration"
want "$(risk_of token src/service_token/check.py 'rep 1 "+x = 1"')" RISK_REASON path "a credential token path"
want "$(risk_of topic src/token_analysis.py 'rep 1 "+x = 1"')" RISK normal "a topic named token"
want "$(risk_of iac .github/workflows/ci.yml 'rep 1 "+x: 1"')" RISK_REASON iac "a workflow"
want "$(risk_of iactest .github/workflows/run-tests.yml 'rep 1 "+x: 1"')" RISK_REASON iac "a workflow named after tests"
want "$(risk_of tftest terraform/test/main.tf 'rep 1 "+x = 1"')" RISK_REASON iac "terraform under a test directory"
want "$(risk_of cdkpre infra-cdk/lib/x.ts 'rep 1 "+x"')" RISK_REASON iac "a prefixed cdk directory"
want "$(risk_of dockersuf docker/api.Dockerfile 'rep 1 "+x"')" RISK_REASON iac "a named Dockerfile"
want "$(risk_of camel src/AuthService.java 'rep 1 "+x"')" RISK_REASON path "a camel-case auth file"
want "$(risk_of camel2 src/requireAuth.ts 'rep 1 "+x"')" RISK_REASON path "auth at the end of a name"
want "$(risk_of acro src/JWTVerifier.kt 'rep 1 "+x"')" RISK_REASON path "an acronym in a name"
want "$(risk_of author src/authorList.ts 'rep 1 "+x"')" RISK normal "author is not auth"
want "$(risk_of migphp database/migrations/2026_users.php 'rep 1 "+x"')" RISK_REASON path "a migration in any language"
want "$(risk_of snake src/job.py 'rep 4 "+client_secret = 1"')" RISK_REASON body "snake_case secrets"
want "$(risk_of skillmd plugins/a/skills/b/SKILL.md 'rep 501 "+x"')" RISK_REASON size "a skill definition is shipped"
want "$(risk_of cr src/job.py 'printf "+x\rdiff --git a/t b/tests/t\n"; rep 4 "+password"')" RISK_REASON body "a carriage return cannot fake a header"

printf 'diff --git a/src/auth.py b/src/access.py\nsimilarity index 90%%\nrename from src/auth.py\nrename to src/access.py\n' > "$TMP/rename.patch"
want "$(python3 "$SCRIPTS/fr-risk.py" "$TMP/rename.patch" | tr '=' ' ' | sed 's/ /: /')" RISK_REASON path "a rename away from an auth path"

printf 'not a patch\n' > "$TMP/garbage.patch"
python3 "$SCRIPTS/fr-risk.py" "$TMP/garbage.patch" >/dev/null 2>&1 && bad "an unknown patch format" "non-zero exit" "0" \
  || ok "an unknown patch format fails"

G -C "$TMP/repo-high" config color.ui always
G -C "$TMP/repo-high" config diff.noprefix true
OUT="$(cd "$TMP/repo-high" && bash "$SCRIPTS/fr-packet.sh" "$TMP/pk-high")"
want "$OUT" RISK_REASON path "forced colour and missing prefixes do not hide the change"

sed -i.bak "s/^DIFF_CMD=.*/DIFF_CMD='echo not-a-patch'/" "$TMP/pk-normal/state.env"
OUT="$(cd "$TMP/repo-normal" && bash "$SCRIPTS/fr-packet.sh" "$TMP/pk-normal" 2>/dev/null)"
want "$OUT" RISK high "a failed classifier means high"
want "$OUT" RISK_REASON classifier_failed "a failed classifier is named"

HEAD_SHA="$(G -C "$TMP/repo-asked" rev-parse HEAD)"
grep -qx "BEFORE_REV=" "$TMP/pk-asked/packet/scope.txt" && ok "an unknown diff base leaves BEFORE_REV empty" \
  || bad "BEFORE_REV with a bad base" "empty" "$(grep BEFORE_REV "$TMP/pk-asked/packet/scope.txt")"
sed -i.bak -e "s/^DIFF_BASE='x'$/DIFF_BASE='$HEAD_SHA'/" "$TMP/pk-asked/state.env"
(cd "$TMP/repo-asked" && bash "$SCRIPTS/fr-packet.sh" "$TMP/pk-asked") > /dev/null
grep -qx "BEFORE_REV=$HEAD_SHA" "$TMP/pk-asked/packet/scope.txt" && ok "BEFORE_REV is the diff base" \
  || bad "BEFORE_REV" "$HEAD_SHA" "$(grep BEFORE_REV "$TMP/pk-asked/packet/scope.txt")"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
