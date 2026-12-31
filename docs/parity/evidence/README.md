# Evidence storage

Run records for the parity matrix live in this directory. Add a record only when
the run exists. Link each record from the changed matrix cells and from the
ledger in [Environments and evidence](../environments.md), and record the field
names and applicability required there.

## Naming

Use `<lane>-<target>-<run-id>.md`. Examples are `D-x64-20270101-a.md` and
`L-async-arm64-20270101-a.md`. Use one file for one run and its artifacts. Keep
long logs outside the repository and link them from the record.

## Record template

```markdown
# Run <run-id>

- Run ID: <run-id>
- Lane: <lane>
- Scope: <capability IDs or suite names>
- Outcome: <pass | fail | skipped | unavailable>
- Started at (UTC): <UTC timestamp>

## Metadata

- bfuser revision: <commit>
- Reference revision: b5b0f1d681914755582087bfe8b86bf754ff6509
- Blood version: 0.0.29
- Target: <linux-x64 | linux-arm64>
- CPU mode: <default | BLOOD_CPU=generic>
- libc: <glibc version>
- Kernel: <uname -r>
- FUSE ABI ceiling: <value>
- Negotiated ABI: <value>
- Negotiated capabilities: <accepted and refused flags>
- Mount mode: <direct | fusermount3 | fusermount | external_fd | n/a>
- Helper version: <value | n/a>
- Privilege: <uid, euid, capabilities, user namespace>
- /dev/fuse: <presence and access>
- /etc/fuse.conf: <relevant settings | n/a>
- Workers: <count | n/a>
- Descriptor mode: <shared | cloned | n/a>
- Connection kind: <owned | external | n/a>
- Backing mode: <none | open_close | passthrough | n/a>
- Suite revisions: <value | n/a>
- Filters and exclusions: <value | n/a>
- Command: `<exact command>`

## Results

| Capability ID | Case | Outcome | Kernel-visible result | Callback or reply result | Notes |
| --- | --- | --- | --- | --- | --- |
| <ID> | <case> | <pass or fail or skipped or unavailable> | <observed value> | <observed value> | <reason for skip or unavailable> |

## Artifacts

- <path or URL>
```

Skipped and unavailable cases do not count as passes. A run from one environment
does not stand in for another environment. Mount-free hosted records store the
per-row mapped results from `scripts/parity/record_mount_free_evidence.py` and
link the workflow artifact containing `blood-results.json`, `row-results.tsv`,
`row-results.md`, `summary.md`, and `metadata.txt`.
