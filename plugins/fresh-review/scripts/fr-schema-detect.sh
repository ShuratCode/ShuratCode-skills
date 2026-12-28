#!/usr/bin/env bash

set -u

RUN_DIR="${1:?usage: fr-schema-detect.sh <RUN_DIR>}"
STATE="$RUN_DIR/state.env"
# shellcheck disable=SC1090
. "$STATE"

kv() { printf "%s='%s'\n" "$1" "$(printf '%s' "$2" | sed "s/'/'\\\\''/g")" >> "$STATE"; }

{ read -r CHANGES; read -r FILES; read -r HITS; } < <(
  python3 - "$RUN_DIR/packet/diff.patch" "$RUN_DIR/packet/schema-changes.tsv" "${SOURCE_ROOT:-.}" <<'PY'
import functools
import os
import re
import sys

patch_path, out_path, source_root = sys.argv[1:4]

NOT_SHIPPED = re.compile(
    r"(^|/)(tests?|__tests__|specs?|e2e|fixtures?|testdata|__snapshots__|docs?|\.lattice)/"
    r"|(^|/)conftest\.py$|_test\.go$|\.(test|spec)s?\.[cm]?[jt]sx?$"
    r"|\.(md|mdx|rst|snap|svg|lock|txt)$"
    r"|(^|/)(package-lock\.json|pnpm-lock\.yaml|go\.sum)$",
    re.I,
)
TEST_NAME = re.compile(r"(^|/)test_[^/]*\.py$|[._-](test|spec)s?\.(py|go|rb|[cm]?[jt]sx?)$", re.I)
MIGRATION_FILE = re.compile(r"(^|/)(migrations?|alembic/versions|db/migrate)/[^/]+$", re.I)
SCHEMA_PATH = re.compile(
    r"(^|/)(migrations?|alembic/versions|db/migrate|changelogs?/db|db/changelogs?|liquibase|flyway)/.+\.(sql|py|rb|[cm]?[jt]s|java|kt|cs|php|go|xml|ya?ml|json)$"
    r"|(^|/)(schema|structure)\.(sql|rb)$|(^|/)V\d[\w.]*__[^/]*\.sql$|\.(prisma|dbml)$"
    r"|(^|/)(models|snapshots|ddl|tables?|schemas?)/.+\.sql$",
    re.I,
)
COMMENT = re.compile(r"^\s*(#|//|--|/\*|\*)")

TABLE = re.compile(
    r"\b(op|migrations)\.(create_table|drop_table|rename_table|CreateModel|DeleteModel|AlterModelTable)\("
    r"|\b(create|drop|rename|alter)_?[tT]able\(|\.schema\.(createTable|alterTable|dropTable|table)\("
    r"|\b(create|drop|rename|change)_table(_if_not_exists|_transaction)?\b|\.using\([\"']iceberg\b"
    r"|__tablename__|\bdb_table\s*=|\btable\s*=\s*True\b|=\s*(sa\.|db\.)?Table\("
    r"|\(\s*(models\.Model|DeclarativeBase|db\.Model)\s*\)"
    r"|@(Entity|Table|Document|DynamoDBTable|DynamoDbTable)\b"
    r"|\b(pg|mysql|sqlite)Table\(|\bnew\s+(mongoose\.)?Schema\s*[<(]|\bsaveAsTable\(|\.writeTo\("
)
TABLE_SQL = re.compile(
    r"\b(create|alter|drop|rename)\s+(or\s+replace\s+)?((external|foreign|unlogged|transient|materialized|iceberg)\s+)*(table|view|database)\b"
    r"|\busing\s+iceberg\b|\bsystem\.(migrate|snapshot|add_files|register_table)\b",
    re.I,
)
COLUMN = re.compile(
    r"\bop\.(add_column|drop_column|alter_column)\(|\bmigrations\.(AddField|RemoveField|AlterField|RenameField)\("
    r"|\b(add|remove|rename|change)_column\b|\.(add|drop|rename|alter)Column\("
    r"|=\s*(sa\.|db\.)?Column\(|\bsa\.Column\(|\bmapped_column\(|:\s*Mapped\["
    r"|\bColumn\(\s*[\"']|\bgorm:\""
    r"|=\s*models\.\w*(Field|Key)\(|\b(StructField|NestedField(\.(optional|required|of|builder))?)\("
    r"|\b(mergeSchema|merge-schema|accept-any-schema)\b"
    r"|@(Primary(Generated)?Column|Column|JoinColumn|ManyToOne|OneToMany|OneToOne|ManyToMany|CreateDateColumn|UpdateDateColumn)\b"
    r"|<(addColumn|dropColumn|createTable|dropTable|renameColumn|modifyDataType)\b"
)
COLUMN_SQL = re.compile(r"\b(add|drop|alter|rename)\s+column\b", re.I)
SQL_COLUMN = (
    r"^\s*(?!(import|return|from|yield|raise|assert|await|del|not|in|is|and|or|else)\b)"
    r"[`\"\[]?\w+[`\"\]]?\s+(big|small|tiny|medium|long)?(int(eger|\d+)?|serial|(ci)?text|string|n?varchar2?|n?char(acter)?|number|numeric|decimal|money"
    r"|float\d*|double|real|enum|interval"
    r"|bool(ean)?|date(time)?|timestamp\w*|time|uuid|jsonb?|bytea|blob|binary|array|struct|map)\b"
)
COLUMN_DEFINITION = re.compile(SQL_COLUMN, re.I)
RULE = re.compile(
    r"\bop\.(create|drop)_(index|foreign_key|unique_constraint|check_constraint|constraint|primary_key)\("
    r"|\b(add|remove)_(index|foreign_key|reference)\b|\b(Unique|Check|ForeignKey|PrimaryKey)Constraint\("
    r"|\bmigrations\.(Add|Remove)(Index|Constraint)\(|\.partitionedBy\(|\bPartitionSpec\b"
)
RULE_SQL = re.compile(
    r"\b(create|drop)\s+(unique\s+)?index\b|\b(add|drop)\s+constraint\b|\bforeign\s+key\b|\bprimary\s+key\b"
    r"|\bpartitioned\s+by\b|\bpartition\s+field\b|\bidentifier\s+fields\b|\bwrite\s+(locally\s+)?ordered\s+by\b",
    re.I,
)
STORE = re.compile(
    r"\baws_(db_instance|rds_cluster|dynamodb_table|glue_catalog_(table|database)|redshift_cluster|docdb_cluster|s3tables_(table|table_bucket|namespace))\b|\bopen_table_format_input\b"
    r"|\bgoogle_(sql_database(_instance)?|bigquery_(table|dataset)|spanner_database|bigtable_table)\b"
    r"|\bazurerm_(\w*sql_\w+|cosmosdb_\w+)\b"
    r"|\b(dynamodb|ddb)\.(Table|TableV2|CfnTable)\(|\brds\.(DatabaseInstance|DatabaseCluster|ServerlessCluster)\w*\("
    r"|\bglue\.(CfnTable|CfnDatabase|Table|Database)\(|\bs3tables\.\w+\(|\b(Cfn(Table|TableBucket|Namespace|Database)|TableBucket)\("
    r"|AWS::(RDS|DynamoDB|Glue|Redshift|S3Tables)::\w+"
)
MAPPED_FIELDS = (
    (
        re.compile(r"\.[cm]?[jt]s$", re.I),
        re.compile(
            r"^\s*[\"']?\w+[\"']?\s*:\s*(\{\s*type\b|\w+\(|\[?\s*(mongoose\.|Schema\.|(String|Number|Date|Boolean|Buffer|Map)\b))"
        ),
        re.compile(r"\bnew\s+(mongoose\.)?Schema\s*[<(]|\b(pg|mysql|sqlite)Table\(|\bdrizzle-orm/[\w-]+-core\b"),
    ),
    (
        re.compile(r"\.py$", re.I),
        re.compile(r"^\s+\w+\s*:\s*[\"'\w]"),
        re.compile(r"\btable\s*=\s*True\b"),
    ),
    (
        re.compile(r"\.java$", re.I),
        re.compile(r"^\s*(private|protected|public)\s+(?!.*\bstatic\b)[\w<>,.?\[\] ]+\s\w+\s*(=.*)?;"),
        re.compile(r"@(Entity|Embeddable|Document)\b"),
    ),
    (
        re.compile(r"\.(py|java|scala|kt)$", re.I),
        re.compile(
            r"\.((add|remove|rename)_?field|(update|delete|move)_?column|move_?(first|after|before)|add_?required_?column|require_?column"
            r"|make_?column_?optional|set_?identifier_?fields|add_?identity|union_?by_?name(_?with)?)\(",
            re.I,
        ),
        re.compile(r"\.update_?(schema|spec)\(", re.I),
    ),
    (
        re.compile(r"\.(py|scala)$", re.I),
        re.compile(SQL_COLUMN + r"(\s*[(<].*|\s+(not|null|default|comment|generated|primary)\b.*|\s*,?\s*)$", re.I),
        re.compile(r"\bcreate\s+(or\s+replace\s+)?((external|iceberg)\s+)?table\b", re.I),
    ),
)
TEMPORARY = re.compile(r"\bcreate\s+(global\s+|local\s+)?temp(orary)?\s", re.I)

KINDS = (
    ("store", (STORE,)),
    ("table", (TABLE, TABLE_SQL)),
    ("column", (COLUMN, COLUMN_SQL)),
    ("rule", (RULE, RULE_SQL)),
)


@functools.lru_cache(maxsize=None)
def source_of(path):
    full_path = os.path.join(source_root, path)
    if not os.path.isfile(full_path):
        return ""
    try:
        with open(full_path, encoding="utf-8", errors="replace") as source:
            return source.read()
    except OSError:
        return ""


def is_mapped_field(path, text):
    return any(
        file_name.search(path) and field.search(text) and model.search(source_of(path))
        for file_name, field, model in MAPPED_FIELDS
    )


def is_shipped(path):
    if NOT_SHIPPED.search(path):
        return False
    return not TEST_NAME.search(path) or bool(MIGRATION_FILE.search(path))


def kind_of(path, text):
    if COMMENT.search(text) or TEMPORARY.search(text):
        return None
    if path.lower().endswith(".sql") and COLUMN_DEFINITION.search(text):
        return "column"
    if is_mapped_field(path, text):
        return "column"
    return next((kind for kind, patterns in KINDS if any(p.search(text) for p in patterns)), None)


def parse(lines):
    path, in_hunk, old, new = "", False, 0, 0
    for raw in lines:
        line = raw.rstrip("\r\n")
        hunk = re.match(r"^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@", line)
        if line.startswith("diff --git "):
            path, in_hunk = line.replace('"', "").split(" b/", 1)[-1], False
            yield path, 0, "", ""
        elif hunk:
            in_hunk, old, new = True, int(hunk.group(1)), int(hunk.group(2))
        elif in_hunk and line[:1] == "+":
            yield path, new, "+", line[1:]
            new += 1
        elif in_hunk and line[:1] == "-":
            yield path, old, "-", line[1:]
            old += 1
        elif in_hunk and line[:1] in (" ", ""):
            old += 1
            new += 1


rows, recognized = [], False
try:
    with open(patch_path, encoding="utf-8", errors="replace", newline="\n") as patch:
        lines = patch.readlines()
except OSError:
    print("unknown")
    print(0)
    print(0)
    sys.exit()

for path, number, sign, text in parse(lines):
    recognized = True
    if not is_shipped(path):
        continue
    if not sign:
        if SCHEMA_PATH.search(path):
            rows.append((path, number, "file", "schema-file", ""))
        continue
    kind = kind_of(path, text)
    if kind:
        rows.append((path, number, "added" if sign == "+" else "removed", kind, text.strip().replace("\t", " ")))

with open(out_path, "w", encoding="utf-8") as out:
    for row in rows:
        out.write("%s\t%d\t%s\t%s\t%s\n" % row)

print("yes" if rows else "no" if recognized or not lines else "unknown")
print(len({row[0] for row in rows}))
print(len(rows))
PY
)

CHANGES="${CHANGES:-unknown}"; FILES="${FILES:-0}"; HITS="${HITS:-0}"
kv DATA_CHANGES "$CHANGES"

printf '%s\n' "=== FRESH-REVIEW DATA CHANGES ===" \
  "DATA_CHANGES: $CHANGES" \
  "SCHEMA_FILES: $FILES" \
  "SCHEMA_HITS: $HITS" \
  "=== END ==="
