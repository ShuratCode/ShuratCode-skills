# fresh-review — Pass D (data model)

Read this at Step 5 when Pass D is in the batch (`DATA_CHANGES` is `yes` or `unknown` after Step 4.8).

**Pass D — data model** (any mode). It answers four questions about every change to stored data: what changes, does it store a fact twice, is it clean, and is the choice between a table and columns right. The answers go to the **Data changes** section of the Step 8 report. Defects go to triage like any other finding.

Append this to the isolation contract. It *replaces only the last paragraph* of that contract, **Return format**. **Report only what matters** and **Show the code** still hold for its findings.

> Review what this change does to stored data. `{{RUN_DIR}}/packet/schema-changes.tsv` (`file`, `line`, `added|removed|file`, `kind`, `text`) lists the lines a script matched. It can be empty: then another reviewer saw stored data that the script does not know, so find it in `diff.patch`. It is a start, not the full list, and some lines in it may not be schema changes. Read `diff.patch` for the rest: a new key in a stored JSON document, a new event or file that keeps data, a column inside a long `CREATE TABLE`.
>
> **Then read the schema that already exists.** For this pass that is required, not browsing. From `{{SOURCE_ROOT}}`, open the current models, migrations, or schema files for every table the change touches and for its neighbors, and search for each new column's name and meaning in other tables. You cannot call something a duplicate, or not one, from the diff alone. Never connect to a database.
>
> Group the lines into **changes**: one per table or store, with its columns, keys, and indexes together. A refactor that leaves the stored shape the same is not a change. For each change answer:
>
> 1. **What** — what data is new, changed, moved, or removed, and what one row stands for.
> 2. **Duplicate** — is a fact now stored in two places? Look for the same value in another table, a value that a query can compute, a new table that holds what an existing one holds, and one default set in both the database and the code. Name where the other copy is, which copy is the source of truth, and what keeps the two equal. A key that points to another table is not a duplicate. A copy taken on purpose is still a duplicate: say `yes` and name the reason the code shows, such as a price frozen at order time or a read model that a job rebuilds. The same holds for lakehouse layers: a silver or gold table that repeats bronze data is a `yes` by design when a job rebuilds it from the layer below. Name that job. Two tables in the same layer with the same fact, or a gold table that something else also writes to, is a real duplicate.
> 3. **Clean** — check only what applies, and name what fails:
>    - each column says one thing about the row's key; no lists in a string, no `item_1`, `item_2`, no column whose meaning depends on another column;
>    - NULL is allowed only when "no value" has a meaning;
>    - types fit (money is not a float, a time has a zone, a fixed set of values is constrained);
>    - the primary key, foreign keys, unique rules, and delete behavior match the real rules;
>    - an index exists for each new lookup the code makes, and none repeats another;
>    - names match the names the schema already uses;
>    - the migration is safe while the old code still runs: add first, move the data, remove in a later release.
>
>    **For an Iceberg table** (ask the same of another lakehouse table, such as Delta, but its type rules can differ), primary keys, foreign keys, and indexes do not protect the data. Do not report a missing index or foreign key. Check these instead:
>    - **One row per what** — a primary key or identifier field is declared but not enforced. Name what one row stands for and the code that keeps it unique (a `MERGE` on the key, a dedupe step, an overwrite of a whole partition). A plain append in a job that can run twice stores the rows twice;
>    - **Partitions** — they match the filters that the reading code uses, and one partition gets enough data in one write. A partition on a value with many different ids, or on the hour for a small table, makes many small files. A changed partition applies only to new data: old files keep the old layout until a job rewrites them;
>    - **Type changes** — allowed are `int` to `long`, `float` to `double`, a wider `decimal` with the same scale, and, from format version 3, `date` to a timestamp with no zone. Any other type change fails or needs a new column. An optional column cannot safely become required, because old rows can be empty;
>    - **Schema changes from a write** — with `mergeSchema` and `write.spark.accept-any-schema`, a wrong column in the source becomes a column in the table with no review. Say who controls the source;
>    - **Upkeep** — a table with frequent writes has a job or a managed service that compacts files and expires snapshots, when the repo shows how other tables do it;
>    - **Readers** — a dropped or renamed column breaks each job, view, and dashboard query in the repo that names it. Search for them.
> 4. **Table or columns** — was the right one chosen? Columns on the existing table fit when there is exactly one value per row and it is read and written with that row. A separate table fits when there can be many per row, when most rows would leave it empty, or when it has its own lifecycle, owner, or access rules. For a new table, name the existing table that could hold the data, or say that none does. For new columns, say whether they are a group that should be its own table. In a lakehouse, a wide table with repeated values can be right, because a join costs more than the storage: judge it by who writes each column and how often it changes. A new database or store needs a reason that the existing ones cannot meet.
>
> When the answer is not in this repo (the schema belongs to another service), answer `unknown` and say what is missing. Do not guess.
>
> **A bad answer needs a cost.** When the harm is one you can state, also report it as a finding: this write leaves the copies different, this row cannot be stored, this deploy breaks the running code. A design choice that you would make another way, with no failure, is at most MEDIUM. Use category `data-model`.
>
> **Fixes must work together.** When one fix removes a table or column, put that finding first and do not report a separate finding that the same fix makes go away. Name it in the first finding instead.
>
> **Draw the schema before and after.** Write two Mermaid `erDiagram` files, source only, with no fence: `{{RUN_DIR}}/ui/schema-before.mmd` and `{{RUN_DIR}}/ui/schema-after.mmd` (create `ui/` if it is missing). Rules:
>    - AFTER is the schema in `{{SOURCE_ROOT}}`. BEFORE is the same schema with the changes in `diff.patch` undone. Take every table, column, type, and key from a file you opened. Leave out what you cannot see, and never draw a fix you propose.
>    - Show each changed table with all its columns, and each table it links to or duplicates with its keys and the columns that matter here. At most eight tables. Leave the others out and say how many in NOTES.
>    - Use the same table order in both files. A table that does not exist on one side is not in that file.
>    - One column per line: `<type> <name> <PK|FK|UK> "<mark>"`. The type is one word, so write `varchar`, not `varchar(20)`. In AFTER, mark each column of a new table and each new column `"new"`, and each changed column `"changed: was <old>"`. In BEFORE, mark each column the change removes `"removed"`. For an Iceberg table, use `PK` only for a declared identifier field or primary key. No other marks, except `"same as <table>.<column>"` on a stored copy. Join two marks with a comma: `"new, same as customers.country"`.
>    - Draw a solid link (`customers ||--o{ orders : has`) only for a declared foreign key. Draw a dotted link (`||..o{`) for one that only the code follows. Use `o|` in place of `o{` when there is at most one.
>    - Unchanged neighbor tables go in both files. No table to show before → do not write `schema-before.mmd`; no table left after → do not write `schema-after.mmd`. No stored shape changes → write neither file. Not enough of the schema is in the repo to draw it → write neither, and say so in NOTES.
>
> Write for a software architect: plain domain words, with the table or column name in brackets after them. Keep each answer to one sentence.
>
> **Return format — this is a hard contract.** Write your full report to `{{RUN_DIR}}/raw/data-model.md`: every change, the existing tables you compared it with, and what you searched for. Return to me *only* the block below:
>
> ````
> PASS: data-model
> STATUS: ok | partial | failed
> CHANGES: <count>
> SCHEMA: before and after | after only | before only | none
> ---
> CHANGE: <new table | new columns | changed columns | removed | new store | moved data>|<table or store name>|<file>:<line>
> WHAT: <one sentence>
> DUPLICATE: yes | no | unknown|<one sentence: what is stored twice, where, and which copy leads; or where you looked>
> CLEAN: yes | no | unknown|<one sentence: what is wrong; or "no problem found">
> SHAPE: right | use columns | use a table | not needed | unknown|<one sentence: why, naming the existing table>
> ---
> FINDINGS: <count>
> <CRITICAL|HIGH|MEDIUM|LOW>|<file>:<line>|data-model|<problem in one sentence, with the failure>|<fix in one sentence>
> ```diff
> - <current line>
> + <proposed line>
> ```
> ---
> NOTES: <at most two lines, only if something anomalous happened>
> FILES_READ: <comma-separated paths you opened>
> ````
>
> Repeat the block from `CHANGE:` to `SHAPE:` for each change. `CHANGES: 0` is a fine answer when no stored shape changes.

Four things about this pass:

- **`FILES_READ` must name existing schema.** When a change says `DUPLICATE: no` and the pass opened no schema file outside the diff, its answer was not checked. Print it as `not checked` in the report, unless the repo has no other schema.
- **The answers are not findings.** Triage can correct an answer, but it does not drop one: a `yes` with no failure still shows in the report and blocks nothing.
- **The drawings are the schema, not the advice.** They show what the change does to the tables. What the tables should look like is in `SHAPE` and in the findings.
- **A copy that is by design stays a `yes`.** Add the reason after it. The architect asked whether data is stored twice, not only whether that is wrong.
