#!/usr/bin/env bash

set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
DETECT="$HERE/../scripts/fr-data-detect.sh"
[ -f "$DETECT" ] || { echo "cannot find fr-data-detect.sh next to $HERE"; exit 2; }

PASS=0; FAIL=0
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
RUN="$TMP/run"
NO_PLUGINS="$TMP/home-empty"
WITH_SPARKPILOT="$TMP/home-sparkpilot"
mkdir -p "$NO_PLUGINS"

ok()  { printf '  ok   %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL %s\n       want %s / got %s\n' "$1" "$2" "$3"; FAIL=$((FAIL + 1)); }
key() { printf '%s\n' "$1" | grep "^$2:" | head -1 | sed "s/^$2: //"; }
want() {
  local got; got="$(key "$1" "$2")"
  [ "$got" = "$3" ] && ok "$4 — $2=$3" || bad "$4" "$2=$3" "$2=$got"
}
has()   { grep -qF -- "$2" "$1" 2>/dev/null && ok "$3" || bad "$3" "$2 in $(basename "$1")" "missing"; }
lacks() { grep -qF -- "$2" "$1" 2>/dev/null && bad "$3" "no $2 in $(basename "$1")" "present" || ok "$3"; }

fresh_run() {
  rm -rf "$RUN"; mkdir -p "$RUN/packet" "$RUN/src"
  : > "$RUN/packet/diff.patch"
  printf "SOURCE_ROOT='%s'\nREPO_ROOT='%s'\n" "$RUN/src" "$RUN/src" > "$RUN/state.env"
}
change() {
  local path="$1" added="$2" source="${3:-$2}"
  mkdir -p "$RUN/src/$(dirname "$path")"
  printf '%s\n' "$source" > "$RUN/src/$path"
  { printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1,1 +1,9 @@\n' "$path" "$path" "$path" "$path"
    printf '%s\n' "$added" | sed 's/^/+/'; } >> "$RUN/packet/diff.patch"
}
detect() { HOME="${1:-$NO_PLUGINS}" bash "$DETECT" "$RUN"; }
one() { fresh_run; change "$@"; detect; }

sparkpilot_version() {
  local root="$WITH_SPARKPILOT/.claude/plugins/cache/some-market/sparkpilot/$1"
  mkdir -p "$root/skills/spark-debugging" "$root/docs"
  printf '%s\n' '# Spark debugging' '### 3. Gather' 'run the collector' \
    '### 3.5 Spark code review (correctness + efficiency)' "checklist of $1" \
    '```python' '# not a heading' '```' 'read `${CLAUDE_PLUGIN_ROOT}/docs/iceberg.md`' \
    '### 4. Propose the fix' 'open the job run' > "$root/skills/spark-debugging/SKILL.md"
  echo "iceberg notes of $1" > "$root/docs/iceberg.md"
}
sparkpilot_version 0.9.0
sparkpilot_version 0.10.0
sparkpilot_version 0.11.0
touch "$WITH_SPARKPILOT/.claude/plugins/cache/some-market/sparkpilot/0.11.0/.orphaned_at"

printf '\n\033[1mfr-data-detect.sh\033[0m\n'

OUT="$(one jobs/daily.py 'df = df.join(events, "id")' $'from pyspark.sql import functions as F\ndf = df.join(events, "id")')"
want "$OUT" DATA_CHANGE yes "a Spark job whose import is outside the diff"
want "$OUT" DATA_ENGINES spark "a Spark job whose import is outside the diff"
want "$OUT" DATA_CHECKLIST builtin "Spark without sparkpilot"
want "$OUT" SPARKPILOT_VERSION none "Spark without sparkpilot"
has "$RUN/packet/data-files.tsv" $'jobs/daily.py\tspark' "data-files.tsv names the file and its engine"
has "$RUN/state.env" "DATA_CHANGE='yes'" "state.env carries DATA_CHANGE"

want "$(one src/Job.scala 'val s = org.apache.spark.sql.SparkSession.builder')" DATA_ENGINES spark "Scala Spark"
want "$(one models/orders.sql "select * from {{ ref('events') }}")" DATA_ENGINES dbt "a dbt model"
want "$(one etl/pipe.py $'import apache_beam as beam\nbeam.Create([1])')" DATA_ENGINES beam "a Beam pipeline"
want "$(one etl/q.py $'import awswrangler as wr\nwr.athena.read_sql_query(q)')" DATA_ENGINES warehouse "an Athena query from Python"
want "$(one infra/job.ts 'const p = "--conf spark.executor.memory=8g"')" DATA_ENGINES spark "Spark settings in infrastructure code"

want "$(one app/orders.py $'import pandas as pd\nrows = session.query(Order).all()')" DATA_CHANGE no "a plain web backend"
want "$(one db/q.sql 'select id from users where id = 1')" DATA_CHANGE no "a plain SQL query"
want "$(one app/flags.py 'spark_enabled = True')" DATA_CHANGE no "the word spark alone"
want "$(one src/Msg.java 'message.writeTo(out); table.sortKey("id"); // these qualify for a retry')" DATA_CHANGE no \
  "Java names that only look like data code"
want "$(one jobs/w.py $'from pyspark.sql import SparkSession\ndf.writeTo("t").append()')" DATA_ENGINES spark,iceberg "a Spark table write"
want "$(one tests/test_job.py 'from pyspark.sql import SparkSession; SparkSession.builder')" DATA_CHANGE no "a Spark test only"
want "$(one README.md 'run spark-submit job.py')" DATA_CHANGE no "a doc that names Spark"
want "$(one jobs/daily.py '# new note' $'from pyspark.sql import functions as F\n# new note')" DATA_CHANGE no "a comment-only change in a Spark job"
want "$(one infra/job.ts 'const timeout = 5' $'const p = "spark.executor.memory=8g"\nconst timeout = 5')" DATA_CHANGE no \
  "an infrastructure change away from the Spark settings"

fresh_run
printf 'diff --git a/jobs/old.py b/jobs/old.py\ndeleted file mode 100644\n--- a/jobs/old.py\n+++ /dev/null\n@@ -1,2 +0,0 @@\n-import pyspark\n-df.show()\n' \
  > "$RUN/packet/diff.patch"
want "$(detect)" DATA_CHANGE no "a deleted Spark job"

echo 'from pyspark.sql import SparkSession' > "$TMP/outside.py"
fresh_run; change jobs/link.py 'x = 1'
ln -sf "$TMP/outside.py" "$RUN/src/jobs/link.py"
want "$(detect)" DATA_CHANGE no "a symlink out of the source root is not read"

fresh_run; change jobs/daily.py $'from pyspark.sql import SparkSession\ndf.writeTo("t").overwritePartitions()'
OUT="$(detect "$WITH_SPARKPILOT")"
want "$OUT" DATA_ENGINES spark,iceberg "Spark that writes Iceberg"
want "$OUT" DATA_CHECKLIST sparkpilot "sparkpilot is installed"
want "$OUT" SPARKPILOT_VERSION 0.10.0 "the newest install that is still in use"
has "$RUN/packet/data-checklist.md" "checklist of 0.10.0" "the packet holds sparkpilot's review checklist"
has "$RUN/packet/data-checklist.md" "packet/data-iceberg.md" "the checklist points at the packet copy of the Iceberg notes"
lacks "$RUN/packet/data-checklist.md" "open the job run" "the checklist stops before the next sparkpilot step"
lacks "$RUN/packet/data-checklist.md" "run the collector" "the checklist leaves out the earlier sparkpilot steps"
has "$RUN/packet/data-iceberg.md" "iceberg notes of 0.10.0" "the packet holds sparkpilot's Iceberg notes"

fresh_run; change models/orders.sql "select * from {{ ref('events') }}"
OUT="$(detect "$WITH_SPARKPILOT")"
want "$OUT" DATA_CHECKLIST builtin "sparkpilot does not cover dbt"

echo '# renamed' > "$WITH_SPARKPILOT/.claude/plugins/cache/some-market/sparkpilot/0.10.0/skills/spark-debugging/SKILL.md"
fresh_run; change jobs/daily.py $'from pyspark.sql import SparkSession\ndf.count()'
want "$(detect "$WITH_SPARKPILOT")" DATA_CHECKLIST builtin "sparkpilot no longer has the checklist section"

fresh_run; rm "$RUN/packet/diff.patch"
want "$(detect 2>/dev/null)" DATA_CHANGE failed "a detector that cannot read the diff says so"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
