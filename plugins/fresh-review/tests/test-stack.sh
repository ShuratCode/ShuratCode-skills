#!/usr/bin/env bash

set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS="$HERE/../scripts"
PASS=0; FAIL=0
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

G() { git -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }
ok()  { printf '  ok   %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL %s\n       want %s / got %s\n' "$1" "$2" "$3"; FAIL=$((FAIL + 1)); }
key() { grep "^$2:" "$1" | head -1 | sed "s/^$2: *//"; }
want() {
  local got; got="$(key "$1" "$2")"
  [ "$got" = "$3" ] && ok "$4 — $2=$3" || bad "$4" "$2=$3" "$2=$got"
}

BIN="$TMP/bin"
mkdir -p "$BIN"
cat > "$BIN/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "pr list") cat "$GH_PR_LIST" ;;
  "pr view")
    python3 - "$GH_PR_LIST" "$3" "${*: -1}" <<'PY'
import json, sys
prs = json.load(open(sys.argv[1]))
ref = sys.argv[2]
for pr in prs:
    if str(pr["number"]) == ref or pr["headRefName"] == ref:
        print(pr["baseRefName"] if sys.argv[3] == ".baseRefName" else json.dumps(pr)); sys.exit(0)
sys.exit(1)
PY
    ;;
  "repo view") echo "https://github.com/acme/widgets" ;;
  *) echo "stub gh: unexpected: $*" >&2; exit 9 ;;
esac
EOF
chmod +x "$BIN/gh"
export PATH="$BIN:$PATH"

ORIGIN="$TMP/origin"
mkdir -p "$ORIGIN"
G -C "$ORIGIN" init -q -b main
echo base > "$ORIGIN/readme.txt"
G -C "$ORIGIN" add -A && G -C "$ORIGIN" commit -q -m base
MAIN_SHA="$(G -C "$ORIGIN" rev-parse HEAD)"

lines() { seq 1 "$2" | sed "s/^/value_$1 = /"; }
branch() { # name parent pr-number setup...
  local name="$1" parent="$2" number="$3"; shift 3
  G -C "$ORIGIN" checkout -q -b "$name" "$parent"
  "$@"
  G -C "$ORIGIN" add -A && G -C "$ORIGIN" commit -q -m "$name"
  G -C "$ORIGIN" update-ref "refs/pull/$number/head" "$(G -C "$ORIGIN" rev-parse HEAD)"
}
f1() { mkdir -p "$ORIGIN/lib"; lines a 120 > "$ORIGIN/lib/a.py"; }
f2() { lines b 5 >> "$ORIGIN/lib/a.py"; }
f3() { echo "check = 1" > "$ORIGIN/auth.py"; }
f4() { mkdir -p "$ORIGIN/docs"; lines d 100 > "$ORIGIN/docs/d.txt"; }
f5() { mkdir -p "$ORIGIN/other"; lines e 100 > "$ORIGIN/other/e.txt"; }
branch f1 main 41 f1
branch f2 f1 42 f2
branch f3 f2 43 f3
branch f4 f3 44 f4
branch f5 f4 45 f5
G -C "$ORIGIN" checkout -q main

pr_list() { # out  number:head:base[:fork]...
  python3 - "$@" <<'PY'
import json, sys
out = sys.argv[1]
prs = []
for spec in sys.argv[2:]:
    n, head, base, *fork = spec.split(":")
    prs.append({"number": int(n), "title": f"SECRET TITLE {n}", "url": f"https://github.com/acme/widgets/pull/{n}",
                "state": "OPEN", "headRefName": head, "baseRefName": base, "headRefOid": "",
                "isCrossRepository": bool(fork)})
json.dump(prs, open(out, "w"))
PY
}
pr_list "$TMP/stack.json" 41:f1:main 42:f2:f1 43:f3:f2 44:f4:f3 45:f5:f4 46:other:main
pr_list "$TMP/forked.json" 41:f1:main 42:f2:f1 43:f3:f2 44:f4:f3 45:f5:f4 47:x:f2
pr_list "$TMP/crossrepo.json" 41:f1:main 42:f2:f1 47:x:f2:fork 48:main:main:fork 46:other:main
export GH_PR_LIST="$TMP/stack.json"
export CLAUDE_CODE_HOST_SESSION_ID="local_coordinator"

WT="$TMP/wt"
git clone -q "$ORIGIN" "$WT"
G -C "$WT" remote set-url origin "git@github.com:acme/widgets.git"
G -C "$WT" config --local "url.$ORIGIN.insteadOf" "git@github.com:acme/widgets.git"
echo ".fresh-review/" > "$WT/.gitignore"
G -C "$WT" add .gitignore && G -C "$WT" commit -q -m ignore

stack() { # label refs [preflight flags...]
  (cd "$WT" && bash "$SCRIPTS/fr-preflight.sh" --stack "$2" "${@:3}" > "$TMP/$1.pf" 2>&1)
  local rd; rd="$(key "$TMP/$1.pf" RUN_DIR)"
  echo "$rd" > "$TMP/$1.rd"
  (cd "$WT" && bash "$SCRIPTS/fr-stack.sh" "$rd" > "$TMP/$1.out" 2>"$TMP/$1.err")
}

printf '\n\033[1mfresh-review stack orchestrator\033[0m\n'

stack disc 43
want "$TMP/disc.pf" MODE stack "preflight --stack"
want "$TMP/disc.out" STACK resolved "one ref discovers the stack"
want "$TMP/disc.out" PRS "41 42 43 44 45" "one ref discovers the stack"
want "$TMP/disc.out" FORK_AT none "a linear stack"
want "$TMP/disc.out" UNITS 5 "one unit per PR"
want "$TMP/disc.out" UNIT_1 "prs=41 lines=122 files=1 risk=normal" "a PR is measured on its own delta"
want "$TMP/disc.out" UNIT_2 "prs=42 lines=7 files=1 risk=normal" "a small PR gets its own unit"
want "$TMP/disc.out" UNIT_3 "prs=43 lines=3 files=1 risk=high" "a high-risk PR is marked"

RD="$(cat "$TMP/disc.rd")"
H1="$RD/handoff/unit-1.md"
[ "$(head -1 "$H1")" = "/fresh-review:review --pr 41" ] \
  && ok "the first unit hands off --pr <n>" \
  || bad "unit 1 invocation" "--pr 41" "$(head -1 "$H1")"
[ "$(head -1 "$RD/handoff/unit-3.md")" = "/fresh-review:review --pr 43" ] \
  && ok "a single-PR unit hands off --pr <n>" \
  || bad "unit 3 invocation" "--pr 43" "$(head -1 "$RD/handoff/unit-3.md")"
[ "$(head -1 "$RD/handoff/unit-1-rereview.md")" = "/fresh-review:review --pr 41 --delta" ] \
  && ok "a unit's re-review handoff adds --delta" \
  || bad "unit 1 re-review invocation" "--pr 41 --delta" "$(head -1 "$RD/handoff/unit-1-rereview.md")"
stack flags 43 --codex --understood
FRD="$(cat "$TMP/flags.rd")"
[ "$(head -1 "$FRD/handoff/unit-3.md")" = "/fresh-review:review --pr 43 --codex" ] \
  && ok "--codex carries over to every handoff" \
  || bad "flag carry-over" "--pr 43 --codex" "$(head -1 "$FRD/handoff/unit-3.md")"
grep -q -- "--understood" "$FRD"/handoff/*.md \
  && bad "--understood never carries over" "absent" "found" || ok "--understood never carries over"
grep -q "SECRET TITLE" "$RD"/handoff/*.md \
  && bad "handoffs carry no PR titles" "no title" "title found" \
  || ok "handoffs carry no PR titles"
grep -q 'only when its `from` or `from-session` is that id' "$H1" && grep -q '`local_coordinator`' "$H1" \
  && ok "the handoff accepts a relayed approval from the coordinator only" \
  || bad "relayed approval" "coordinator id and sender rule" "$(grep approval "$H1")"
CLAUDE_CODE_HOST_SESSION_ID="" stack nohost 43
grep -q "only the user's own message in this session" "$(cat "$TMP/nohost.rd")/handoff/unit-1.md" \
  && ok "with no coordinator id no relayed approval counts" || bad "no coordinator id" "own message only" "missing"
grep -q "DELTA: none.*still end with that line" "$RD/handoff/unit-1-rereview.md" \
  && ok "an empty re-review still reports the last verdict" || bad "empty re-review" "report rule" "missing"
grep -q "DELTA: none" "$H1" && bad "first review handoff" "no re-review rule" "found" \
  || ok "the first handoff has no re-review rule"
[ -s "$RD/stack/pr-42/packet/diff.patch" ] && ok "each PR keeps a packet for the fit check" \
  || bad "fit packet" "stack/pr-42/packet/diff.patch" "missing"
grep -q "SECRET TITLE 41" "$RD/stack/plan.md" && ok "the plan shows titles to the human" \
  || bad "plan titles" "SECRET TITLE 41" "missing"
python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); assert r["mode"]=="stack" and len(r["stack"]["units"])==5' \
  "$RD/run.json" && ok "run.json records the stack plan" || bad "run.json" "mode stack, 5 units" "$(cat "$RD/run.json")"
[ -z "$(G -C "$WT" for-each-ref refs/fresh-review/)" ] && ok "temporary stack refs are deleted" \
  || bad "temp refs" "none" "$(G -C "$WT" for-each-ref refs/fresh-review/)"
[ -z "$(G -C "$WT" status --porcelain)" ] && ok "the user's checkout is untouched" \
  || bad "checkout" "clean" "$(G -C "$WT" status --porcelain)"

grep -q "STACK REPORT — .* · unit 1/5 · PRs #41 · <VERDICT> · blockers <n>" "$H1" \
  && ok "the handoff asks for a stack report line" || bad "report line" "STACK REPORT template" "$(grep REPORT "$H1")"

status() { bash "$SCRIPTS/fr-stack-status.sh" "$RD" "$@" > "$TMP/status.out"; }
status
want "$TMP/status.out" REPORTED 0/5 "a fresh plan has every unit pending"
want "$TMP/status.out" STACK_VERDICT pending "a fresh plan has every unit pending"
status 1 approve 0
want "$TMP/status.out" UNIT_1 "prs=41 state=APPROVE blockers=0" "a unit report is recorded"
want "$TMP/status.out" STACK_VERDICT pending "units still pending"
status 2 request-changes 2
want "$TMP/status.out" STACK_VERDICT REQUEST-CHANGES "one unit with blockers blocks the stack at once"
status 2 approve-with-comments 0; status 3 approve 0; status 4 approve 0; status 5 approve 0
want "$TMP/status.out" REPORTED 5/5 "a unit can be reported again after fixes"
want "$TMP/status.out" STACK_VERDICT APPROVE-WITH-COMMENTS "the stack takes its weakest unit"
status 5 skipped
want "$TMP/status.out" STACK_VERDICT INCOMPLETE "a skipped unit leaves the stack incomplete"
status 9 approve 0
want "$TMP/status.out" REASON no_such_unit "an unknown unit is refused"
status 1 lgtm 0
want "$TMP/status.out" REASON bad_verdict "an unknown verdict is refused"

stack single 46
want "$TMP/single.out" NEXT review_here "a stack of one PR is reviewed in this session"
want "$TMP/single.out" REVIEW_ARGS "--pr 46" "a stack of one PR is reviewed in this session"
[ -z "$(ls "$(cat "$TMP/single.rd")/handoff" 2>/dev/null)" ] && ok "a stack of one PR writes no handoff" \
  || bad "single-PR handoff" "none" "$(ls "$(cat "$TMP/single.rd")/handoff")"
want "$TMP/disc.out" NEXT handoff "a stack of several PRs hands off"

stack order "42,41"
want "$TMP/order.out" PRS "41 42" "given refs are put in stack order"
want "$TMP/order.out" UNITS 2 "given refs are put in stack order"

stack mixed "42 44 41"
want "$TMP/mixed.out" PRS "41 42 44" "a base comes before the PR on top of it, unrelated PRs stay"

stack gap "41 43"
want "$TMP/gap.out" UNITS 2 "unlinked PRs are planned together"
want "$TMP/gap.out" UNIT_2 "prs=43 lines=3 files=1 risk=high" "a gap uses the PR's own base branch"

stack url "https://github.com/acme/widgets/pull/41"
want "$TMP/url.out" PRS "41 42 43 44 45" "a pull URL for this repo"
stack foreign "https://github.com/other/repo/pull/41"
want "$TMP/foreign.out" REASON foreign_repo "a pull URL for another repo"
stack junk "not-a-pr"
want "$TMP/junk.out" REASON bad_stack_ref "a ref that is not a PR"

GH_PR_LIST="$TMP/forked.json" stack fork 41
want "$TMP/fork.out" PRS "41 42" "a branching stack stops at the fork"
want "$TMP/fork.out" FORK_AT 42 "a branching stack stops at the fork"

GH_PR_LIST="$TMP/crossrepo.json" stack forkchild 41
want "$TMP/forkchild.out" PRS "41 42" "a fork PR on top of the stack is not added"
GH_PR_LIST="$TMP/crossrepo.json" stack forkstart 48
want "$TMP/forkstart.out" PRS 48 "a fork PR with a base-like branch name finds no children"
G -C "$ORIGIN" update-ref refs/pull/47/head "$(G -C "$ORIGIN" rev-parse f3)"
GH_PR_LIST="$TMP/crossrepo.json" stack forknamed "47 42"
want "$TMP/forknamed.out" PRS "42 47" "a fork PR the user names goes on top of its base"
G -C "$ORIGIN" update-ref refs/pull/48/head "$(G -C "$ORIGIN" rev-parse f5)"
G -C "$ORIGIN" update-ref refs/pull/46/head "$(G -C "$ORIGIN" rev-parse f1)"
GH_PR_LIST="$TMP/crossrepo.json" stack forkparent "48 46"
want "$TMP/forkparent.out" PRS "48 46" "a fork PR is not a parent by branch name"
want "$TMP/forkparent.out" UNIT_2 "prs=46 lines=122 files=1 risk=normal" "a PR after a fork is measured on its own base"

refresh() { (cd "$WT" && bash "$SCRIPTS/fr-stack-refresh.sh" "$1" > "$TMP/refresh.out" 2>&1); }
stack fresh "41 42"
SRD="$(cat "$TMP/fresh.rd")"
refresh "$SRD"
want "$TMP/refresh.out" CHANGED none "no new commits leave the packets alone"
want "$TMP/refresh.out" FAILED none "no new commits leave the packets alone"
G -C "$ORIGIN" checkout -q f2
echo "fixed = 1" >> "$ORIGIN/lib/a.py"
G -C "$ORIGIN" commit -q -am fix
G -C "$ORIGIN" update-ref refs/pull/42/head "$(G -C "$ORIGIN" rev-parse HEAD)"
refresh "$SRD"
want "$TMP/refresh.out" CHANGED 42 "a new commit rebuilds that PR's packet"
want "$TMP/refresh.out" FAILED none "a new commit rebuilds that PR's packet"
grep -q "fixed = 1" "$SRD/stack/pr-42/packet/diff.patch" && ok "the rebuilt packet holds the fix" \
  || bad "rebuilt packet" "fixed = 1" "missing"
[ "$(. "$SRD/stack/pr-42/state.env"; echo "$CHECKPOINT_SHA")" = "$(G -C "$ORIGIN" rev-parse f2)" ] \
  && ok "the rebuilt packet names the new head" || bad "new head" "$(G -C "$ORIGIN" rev-parse f2)" "old head"
G -C "$ORIGIN" update-ref -d refs/pull/41/head
refresh "$SRD"
want "$TMP/refresh.out" FAILED 41 "a PR that cannot be fetched is named"
[ -s "$SRD/stack/pr-41/packet/diff.patch" ] && ok "a failed refresh keeps the old packet" \
  || bad "failed refresh" "old packet" "missing"
G -C "$ORIGIN" update-ref refs/pull/41/head "$(G -C "$ORIGIN" rev-parse f1)"
G -C "$ORIGIN" checkout -q main

prune() { (cd "$WT" && FR_RUN_RETENTION=1 bash "$SCRIPTS/fr-log.sh" "$1" >/dev/null 2>&1); }
stack active "41 42"; ACTIVE="$(cat "$TMP/active.rd")"
stack arch "41 42"; ARCH="$(cat "$TMP/arch.rd")"
stack stale "41 42"; STALE="$(cat "$TMP/stale.rd")"
stack closed "41 42"; CLOSED="$(cat "$TMP/closed.rd")"
stack newest "41 42"; NEWEST="$(cat "$TMP/newest.rd")"
bash "$SCRIPTS/fr-stack-status.sh" "$ARCH" 1 approve 0 >/dev/null
bash "$SCRIPTS/fr-stack-status.sh" "$ARCH" 2 arch-pending 0 >/dev/null
bash "$SCRIPTS/fr-stack-status.sh" "$CLOSED" 1 approve 0 >/dev/null
bash "$SCRIPTS/fr-stack-status.sh" "$CLOSED" 2 skipped >/dev/null
touch -t 202001010000 "$STALE/stack/status.tsv" "$ACTIVE" "$ARCH" "$STALE" "$CLOSED"
prune "$NEWEST"
[ -d "$ACTIVE" ] && ok "a stack with pending reviews is not pruned" || bad "active stack" "kept" "pruned"
[ -d "$ARCH" ] && ok "a stack waiting for approval is not pruned" || bad "waiting stack" "kept" "pruned"
[ -d "$STALE" ] && bad "abandoned stack" "pruned" "kept" || ok "an abandoned stack is pruned"
[ -d "$CLOSED" ] && bad "finished stack" "pruned" "kept" || ok "a finished stack is pruned"

(cd "$WT" && bash "$SCRIPTS/fr-preflight.sh" --stack 41 --pr 42 >/dev/null 2>&1)
[ $? -eq 2 ] && ok "--stack with --pr is rejected" || bad "--stack with --pr" "exit 2" "exit $?"
(cd "$WT" && bash "$SCRIPTS/fr-preflight.sh" --since-pr 41 >/dev/null 2>&1)
[ $? -eq 2 ] && ok "--since-pr without --pr is rejected" || bad "--since-pr alone" "exit 2" "exit $?"

resolve() { # label pr since
  (cd "$WT" && bash "$SCRIPTS/fr-preflight.sh" --pr "$2" --since-pr "$3" > "$TMP/$1.pf" 2>&1)
  local rd; rd="$(key "$TMP/$1.pf" RUN_DIR)"
  (cd "$WT" && bash "$SCRIPTS/fr-pr-resolve.sh" "$rd" > "$TMP/$1.out" 2>&1)
  (cd "$WT" && bash "$SCRIPTS/fr-restore.sh" "$rd" >/dev/null 2>&1)
}

resolve unit 42 41
want "$TMP/unit.out" PR resolved "--pr 42 --since-pr 41"
want "$TMP/unit.out" STACK_PRS "41 42" "--pr 42 --since-pr 41"
want "$TMP/unit.out" UNIT_BASE main "--pr 42 --since-pr 41"
want "$TMP/unit.out" REVIEW_KEY pr-42-since-41 "a unit has its own review key"
want "$TMP/unit.out" DIFF_BASE "$MAIN_SHA" "the unit diff starts at the bottom PR's base"

resolve miss 43 99
want "$TMP/miss.out" REASON since_pr_not_below "--since-pr names a PR that is not below"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
