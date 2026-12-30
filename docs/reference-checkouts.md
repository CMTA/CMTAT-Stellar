# Reference checkouts

The authorities this repository cites, and the commit each is cited at. A
citation such as `0_CMTATBaseCore.sol:240-249` is to the file at the commit
below. To check one, clone the repository and check that commit out.

One of them, `CMTAT-equivalency-assessment`, is a git submodule at
`lib/CMTAT-equivalency-assessment`, pinned to the commit below. No build, test or
check needs it. To download it:

```sh
git submodule update --init lib/CMTAT-equivalency-assessment
```

Do not add `--recursive`: that repository has seven submodules of its own, which
are not needed to read the template.

## CMTA — the specification's reference implementations

Each is <https://github.com/CMTA/> followed by the name.

| Repository | Commit | Tag / date | What it is authority for |
| --- | --- | --- | --- |
| `CMTAT` | `658672f1` | **v3.3.0-rc3**, 2026-07-31 | The accepted interpretation of the spec: module decomposition, guard placement, semantics of each item. Its `test/` is the source of the ported tests |
| `SnapshotEngine` | `aa08935` | v0.5.0, 2026-06-09 | Items 15-20. CMTAT's own `mocks/` are not used: spec §4.1 names this repository, and the equivalency criteria map IDs 32–37 to it |
| `RuleEngine` | `ca75429` | v3.0.0-rc6, 2026-08-21 | The registry pattern |
| `Rules` | `283efe7` | v0.6.0, 2026-08-24 | `RuleWhitelist` (item 23), `RuleConditionalTransferLight` (items 21-22) |
| `DebtEngine` | `f6fb806` | v0.2.0, 2024-09-09 | Items 33-36 and the debt attribute structs |
| `IncomeVault` | `7786360` | v1.0.0, 2024-08-14 | Items 27-32 — the only prior art; no CMTAT Solidity equivalent exists. v2.0.0-rc0 (`11caacb`) is cited beside it, always by name |
| `CMTAT-equivalency-assessment` | `bac6380` | v0.4.0 (untagged head; v0.3.0 is the latest tag), 2026-10-05 | The assessment checklist. Its numbering is 1-61 and does **not** align with the spec's 1-42 |

The criteria map against CMTAT **v3.3.0-rc3**, SnapshotEngine **v0.5.0**,
RuleEngine **v3.0.0-rc6** and Rules **v0.6.0**: the four pins above. Template v0.4.0 is
untagged; it labels itself so in its Document Version table and keeps v0.3.0's
criteria and IDs (`docs/open-questions.md`).

## OpenZeppelin — the Soroban idiom

One repository, read for the way it writes contracts and not for what they do.

| Repository | Commit | Version | What it is authority for |
| --- | --- | --- | --- |
| [`stellar-contracts`](https://github.com/OpenZeppelin/stellar-contracts) | `ddc327e` | v0.8.0 | **How** to express something in Rust / Soroban: storage, macros, traits, testing |

A local checkout should match the pinned commit (`git describe --tags`).

No crate of theirs is linked. Their v0.8.0 release and this workspace are both
on `soroban-sdk` 28, so linking is possible; it is decided crate by crate, on
design fit. `docs/README.md` compares the library with this token and gives the
reasons, under "Relationship with the OpenZeppelin library".

When OpenZeppelin publishes a release, compare it with the files listed in
`THIRD-PARTY-NOTICES.md`: a fix there does not arrive here by itself.

Adapted code carries the attribution header `CONTRIBUTING.md` requires, naming the
file and its licence (MIT).

## The specification itself

The PDF is **linked, never copied into this repository**: CMTA's copyright
notice restricts modification and translation of the publication. The
`CMTAT-equivalency-assessment` submodule contains CMTA's own copy.

<https://cmta.ch/content/8cad806da33b5cd9a43849f6d0bafe5f/cmtat-framework-functional-specifications-june-2026.pdf>

15 pages; §3 carries the 42 numbered functionalities. Read it before writing a
conformance test: every test in that suite quotes the sentence it enforces, and
the quote has to come from the source rather than from this repository's
paraphrases of it.

## SEP-41

<https://github.com/stellar/stellar-protocol/blob/master/ecosystem/sep-0041.md>

The token interface is a hard constraint and its **event shapes are part of
that constraint**. Read §Events before touching `events.rs`: it defines two
valid encodings for every event and requires consumers to support both, which is
a choice this contract makes once and applies uniformly (see the module docs
there).
