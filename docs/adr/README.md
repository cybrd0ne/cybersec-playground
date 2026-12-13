# Decision records — open

A record here is a decision that is **proposed or being implemented**. Once the
decision is implemented, its result is written into the current-state documents
(or a check that enforces it) and the record is closed into
[`closed/`](closed/README.md). Rule: [`docs/process/decision-records.md`](../process/decision-records.md).

Read every open record whose subject your change touches. Do not read
`closed/` to learn how the system works: `ARCHITECTURE.md` and the documents it
links say that. Open a closed record only to trace the reasoning behind an
`ADR-NNNN` cited there.

```bash
bash tools/harness/adr.sh new "<title>"                 # propose
bash tools/harness/adr.sh accept <n>                    # decided; implementation starts
bash tools/harness/adr.sh close <n> --outcome <path>    # implemented; result lives at <path>
bash tools/harness/adr.sh reject <n> --reason "<why>"   # not doing it
bash tools/harness/adr.sh supersede <n> --by <m>        # replaced by a later record
bash tools/harness/adr.sh check                         # what CI runs
```

The table is generated (`adr.sh index`); do not edit it by hand.

<!-- adr-index:start -->
| ADR | Title | Status | Date | Closes when |
|---|---|---|---|---|
| [0002](0002-pfsense-is-configured-over-ssh-by-terraform-labs-are-created.md) | pfSense is configured over SSH by Terraform; labs are created and removed by deploy.sh and destroy.sh | Proposed | 2026-12-13 | a lab has been deployed, connected to over OpenVPN and destroyed with these templates, and ARCHITECTURE.md describes the mechanism without the "not applied in AWS" known gap |
<!-- adr-index:end -->
