# fresh-review — Pass P (data performance)

Read this at Step 5 when Pass P is in the batch (`DATA_CHANGE: yes`, or the user asked for a data performance review).

Pass P is an isolated pass. It takes the isolation contract in SKILL.md, and it has one more input: the `packet/data-*` files that `fr-data-detect.sh` wrote. When `DATA_CHECKLIST: sparkpilot`, they hold sparkpilot's own Spark review checklist and its Iceberg notes.

**Do not invoke `/sparkpilot:spark-debugging`, or any other sparkpilot skill, command, or MCP tool in this review.** That workflow starts from a job run: it calls AWS, reads Spark History, and writes its own report. This pass reads code only. A question that only a run can answer goes to `MEASURE`.

Append this task to the isolation contract:

> Review the performance of the data work in this change. The engines are {{DATA_ENGINES}}.
>
> **More inputs**, when they exist:
> - `{{RUN_DIR}}/packet/data-files.tsv` — the changed data files, with their engines. Start with these.
> - `{{RUN_DIR}}/packet/data-checklist.md` — sparkpilot's Spark review checklist. Use it as your first checklist. Take the checks from it, not its workflow, its output format, or its severity words.
> - `{{RUN_DIR}}/packet/data-iceberg.md` — sparkpilot's Iceberg notes. Use the parts on reads, table health, and write patterns.
>
> For each changed read, join, aggregation, and write, ask what happens to the cost when the data grows ten times. Follow a DataFrame to the action that runs it. Open the code that builds an input, when a changed line depends on it. Then check:
>
> 1. **Reads** — a full scan where a date or a key bounds the need; a filter that comes after the join; a function on the partition column; `select *` into a wide shuffle; `inferSchema` on a large read.
> 2. **Shuffles and joins** — a join with no broadcast on a side the code proves is small; a skewed or null-heavy key; a join on a key that is not unique and multiplies rows; two windows or groupings where one does the work; a sort nothing needs.
> 3. **Recomputation** — one lineage run by several actions with no cache; a cache used once, or never released; an action in a loop.
> 4. **Driver and memory** — `collect`, `toPandas`, or a broadcast on data with no upper bound; a window or `collect_list` that holds one whole key in memory.
> 5. **Row-by-row work** — a Python UDF where a built-in function exists; one query, one request, or one commit per row.
> 6. **Writes** — a rewrite of the whole table where only some partitions changed; many small files; `coalesce(1)` on large output; an append that duplicates rows when the job runs again.
> 7. **Settings** — a fixed shuffle partition count, memory size, or worker count that fights autoscaling or adaptive execution.
>
> The same questions apply to the other engines. In dbt and warehouse SQL: a full refresh where an incremental model fits, no partition or cluster filter, a cross join. In Flink and Beam: state with no expiry, a hot key, an unbounded window. In Dask and Ray: `compute` in a loop, a full shuffle, partitions that are too large or too small.
>
> A data bug you find on the way, such as rows multiplied by a join or a pick with no stable order, is a finding too.
>
> **Say only what the code proves.** You have no job run and no table statistics. A finding is one of these:
> - **HIGH** — the code shows that the job fails, or that each run costs more as the history grows, with no bound. Name the input that grows and what breaks: the driver runs out of memory, the job reads all history each day.
> - **MEDIUM** — wasted work that the code proves, with a bound: a second shuffle, a repeated scan, a Python UDF.
>
> When the answer depends on a table's size, its partition spec, its key distribution, or the query plan, and nothing in `{{SOURCE_ROOT}}` settles it, it is not a finding. Put it under `MEASURE`: what to check, and which number would make it a problem. Do not say that partition pruning is lost unless the code wraps or casts the partition column itself. A date column compared with a string literal still prunes. Do not guess a time or a cost.
>
> Fix the largest cost first, and prefer a code change to a bigger cluster. Use the category `data-performance`, or `data-correctness` for a data bug.
>
> Add this section to the return block, just before `NOTES`, at most three lines. Leave it out when there is nothing to measure:
>
> ````
> MEASURE: <count>
> <file>:<line>|<what to check, and the number that makes it a problem>
> ````

## Triage

- **A `data-performance` finding is a blocker only when it is HIGH and you checked the growth in the code**: the input has no bound, and nothing upstream limits it. All others go to bucket 5 at most.
- **`data-correctness` follows the normal blocker bar.**
- **`MEASURE` lines are not findings.** Put them in **Check before merge**, one plain sentence each, inside its limit of three. The rest go to `report.md`. When the engines include `spark` and sparkpilot is installed, add once: `Run /sparkpilot:spark-debugging on a real run to settle this.`

## Failure modes

- **Pass P fails or errors** → log it with `"status":"failed"`, add `data performance not reviewed` to the reduced-coverage line, and continue.
- **`DATA_CHANGE: failed`** → the detector could not read the diff. Do not launch Pass P. Add `data performance not checked` to the reduced-coverage line.
- **`DATA_CHECKLIST: builtin`** → sparkpilot is not installed, does not cover these engines, or no longer has the section. The seven checks above are the checklist. It is not a gap, so print no warning.
