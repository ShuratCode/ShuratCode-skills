#!/usr/bin/env bash

set -u

RUN_DIR="${1:?usage: fr-data-detect.sh <RUN_DIR>}"
STATE="$RUN_DIR/state.env"
# shellcheck disable=SC1090
. "$STATE"

kv() { printf "%s='%s'\n" "$1" "$(printf '%s' "$2" | sed "s/'/'\\\\''/g")" >> "$STATE"; }

{ read -r CHANGE; read -r ENGINES; read -r FILES; read -r CHECKLIST; read -r SPARKPILOT; } < <(
  python3 -I - "$RUN_DIR/packet" "${SOURCE_ROOT:-$REPO_ROOT}" "$HOME/.claude/plugins/cache" <<'PY'
import glob, os, re, sys

packet, source_root, plugin_cache = sys.argv[1:4]
MAX_BYTES = 2_000_000

NOT_SHIPPED = re.compile(
    r"(^|/)(tests?|__tests__|specs?|e2e|fixtures?|testdata|docs?|\.lattice)/"
    r"|(^|/)(test_[^/]*|conftest)\.py$|[._-](test|spec)s?\.(py|[cm]?[jt]sx?)$|(Test|Spec|Suite)\.(scala|java|kt)$",
)
CODE = re.compile(r"\.(py|ipynb|scala|java|kt|r|sql|hql)$", re.I)
CONFIG = re.compile(r"\.(ya?ml|json|toml|conf|properties|tf|tfvars|[cm]?[jt]s|sh)$", re.I)
INERT = re.compile(r"^\s*(#|//|--|\*|/\*|\"{3}|'{3}|(import|from)\s)|^\s*$")

CODE_ENGINES = {
    "spark": r"\b(from|import)\s+(pyspark|awsglue|databricks\.connect)\b|\borg\.apache\.spark\b|\bSparkSession\b|\bspark\.(sql|read|table)\b"
             r"|\bLATERAL\s+VIEW\b|\bINSERT\s+OVERWRITE\s+(TABLE\s+)?\w",
    "iceberg": r"\borg\.apache\.iceberg\b|\bpyiceberg\b|\bUSING\s+ICEBERG\b|table_type['\"]?\s*=\s*['\"]?ICEBERG|format\(['\"]iceberg['\"]\)"
               r"|\boverwritePartitions\(|\brewrite_data_files\b|\bIcebergTable\b",
    "delta": r"\b(from|import)\s+delta\b|\bio\.delta\b|\bUSING\s+DELTA\b|format\(['\"]delta['\"]\)|\bDeltaTable\b",
    "hudi": r"\borg\.apache\.hudi\b|\bUSING\s+HUDI\b|format\(['\"]hudi['\"]\)",
    "flink": r"\bpyflink\b|\borg\.apache\.flink\b",
    "beam": r"\bapache_beam\b|\borg\.apache\.beam\b",
    "dask": r"\b(from|import)\s+dask\b",
    "ray": r"\b(from|import)\s+ray\.data\b|\bray\.data\.",
    "warehouse": r"\b(from|import)\s+(awswrangler|pyathena|snowflake|redshift_connector|trino)\b|\bgoogle\.cloud\s+import\s+bigquery\b"
                 r"|\bPARTITIONED\s+BY\s*\(|(?-i:\b(DISTKEY|SORTKEY)\b)|\bQUALIFY\s+(row_number|rank|dense_rank|count|sum)\b",
}
SPARK_TABLE_WRITE = re.compile(r"\.writeTo\(")
DBT = re.compile(r"\{\{-?\s*(ref|source|config)\s*\(")
CONFIG_ENGINES = {
    "spark": r"\bspark-submit\b|\bspark\.(sql|executor|driver|dynamicAllocation|shuffle|default|serializer|memory|hadoop|emr-serverless)\b"
             r"|\bsparkSubmitParameters\b",
    "iceberg": r"--datalake-formats['\"]?\s*[:=,]?\s*['\"]?iceberg|\bIcebergSparkSessionExtensions\b",
}
compile_all = lambda table: {name: re.compile(rx, re.I) for name, rx in table.items()}
CODE_ENGINES, CONFIG_ENGINES = compile_all(CODE_ENGINES), compile_all(CONFIG_ENGINES)


def changed_lines(patch_path):
    files, deleted = {}, set()
    path, in_hunk = None, False
    with open(patch_path, encoding="utf-8", errors="replace", newline="\n") as patch:
        for line in patch:
            if line.startswith("diff --git "):
                path, in_hunk = line.rstrip("\n").replace('"', "").split(" b/", 1)[-1], False
                files.setdefault(path, [])
            elif line.startswith("@@"):
                in_hunk = True
            elif not in_hunk and line.startswith("deleted file mode"):
                deleted.add(path)
            elif in_hunk and line[:1] in ("+", "-"):
                files[path].append(line[1:].rstrip("\n"))
    return {p: lines for p, lines in files.items() if p not in deleted}


def current_source(path):
    root = os.path.realpath(source_root)
    full = os.path.realpath(os.path.join(root, path))
    if not full.startswith(root + os.sep) or not os.path.isfile(full):
        return ""
    with open(full, encoding="utf-8", errors="replace") as fh:
        return fh.read(MAX_BYTES)


def engines_of(path, lines):
    if NOT_SHIPPED.search(path):
        return []
    changed = "\n".join(lines)
    if CODE.search(path):
        if all(INERT.search(line) for line in lines):
            return []
        text = changed + "\n" + current_source(path)
        found = [name for name, rx in CODE_ENGINES.items() if rx.search(text)]
        if "spark" in found and "iceberg" not in found and SPARK_TABLE_WRITE.search(text):
            found.append("iceberg")
        if path.endswith(".sql") and DBT.search(text):
            found.append("dbt")
        return found
    if CONFIG.search(path):
        return [name for name, rx in CONFIG_ENGINES.items() if rx.search(changed)]
    return []


def newest_sparkpilot():
    def version(path):
        return tuple(int(n) for n in re.findall(r"\d+", os.path.basename(path)))
    installs = [p for p in glob.glob(os.path.join(plugin_cache, "*", "sparkpilot", "*"))
                if os.path.isdir(p) and not os.path.exists(os.path.join(p, ".orphaned_at"))]
    return max(installs, key=version, default=None)


def read_text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def section(markdown, title):
    kept, level, fenced = [], 0, False
    for line in markdown.splitlines():
        if line.lstrip().startswith("```"):
            fenced = not fenced
        heading = None if fenced else re.match(r"(#+)\s+(.*)", line)
        if heading and level and len(heading[1]) <= level:
            break
        if heading and not level and re.search(title, heading[2], re.I):
            level = len(heading[1])
        if level:
            kept.append(line)
    return "\n".join(kept)


def write(name, text):
    with open(os.path.join(packet, name), "w", encoding="utf-8") as fh:
        fh.write(text + "\n")


hits = {p: found for p, lines in changed_lines(os.path.join(packet, "diff.patch")).items()
        if (found := engines_of(p, lines))}
engines = [name for name in [*CODE_ENGINES, "dbt"] if any(name in found for found in hits.values())]
write("data-files.tsv", "\n".join(f"{p}\t{','.join(found)}" for p, found in hits.items()))

checklist, version = "builtin" if hits else "none", "none"
sparkpilot = newest_sparkpilot() if {"spark", "iceberg"} & set(engines) else None
if sparkpilot:
    version = os.path.basename(sparkpilot)
    iceberg = read_text(os.path.join(sparkpilot, "docs", "iceberg.md")) if "iceberg" in engines else ""
    review = section(read_text(os.path.join(sparkpilot, "skills", "spark-debugging", "SKILL.md")), r"\bspark code review\b") \
        if "spark" in engines else ""
    if iceberg:
        write("data-iceberg.md", iceberg)
    if review:
        write("data-checklist.md", review.replace("${CLAUDE_PLUGIN_ROOT}/docs/iceberg.md", "packet/data-iceberg.md"))
    if iceberg or review:
        checklist = "sparkpilot"

print("yes" if hits else "no")
print(",".join(engines) or "none")
print(len(hits))
print(checklist)
print(version)
PY
)

CHANGE="${CHANGE:-failed}"
ENGINES="${ENGINES:-none}"
FILES="${FILES:-0}"
CHECKLIST="${CHECKLIST:-none}"
SPARKPILOT="${SPARKPILOT:-none}"

kv DATA_CHANGE "$CHANGE"
kv DATA_ENGINES "$ENGINES"
kv DATA_CHECKLIST "$CHECKLIST"

printf '%s\n' "=== FRESH-REVIEW DATA DETECT ===" \
  "DATA_CHANGE: $CHANGE" \
  "DATA_ENGINES: $ENGINES" \
  "DATA_FILES: $FILES" \
  "DATA_CHECKLIST: $CHECKLIST" \
  "SPARKPILOT_VERSION: $SPARKPILOT" \
  "=== END ==="
