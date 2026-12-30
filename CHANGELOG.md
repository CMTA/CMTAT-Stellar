# CHANGELOG

Please follow [https://changelog.md/](https://changelog.md/) conventions.

## Semantic Version 2.0.0

Given a version number MAJOR.MINOR.PATCH, increment the:

1. MAJOR version when the new version makes:
   - An incompatible **storage** change, one that cannot be made by adding new keys or new `Option` fields
   - A significant change in the external API (exported functions, events, error codes, role ids) or in the internal architecture
2. MINOR version when the new version adds functionality in a backward compatible manner
3. PATCH version when the new version makes backward compatible bug fixes

See [https://semver.org](https://semver.org)

## Type of changes

- `Summary`: short description of the main changes. It is not a changelog tag.
- `Added` for new features.
- `Changed` for changes in existing functionality.
- `Deprecated` for soon-to-be removed features.
- `Removed` for now removed features.
- `Fixed` for any bug fixes.
- `Security` in case of vulnerabilities.

Reference: [keepachangelog.com/en/1.1.0/](https://keepachangelog.com/en/1.1.0/)

Custom changelog tag:

- `Breaking change`: a breaking change of the storage layout, of the exported interface, or of the interfaces between the token and its companion contracts (engines, rules, role provider, registry, vault)
- `Dependencies`: Rust crates (`soroban-sdk`), Rust toolchain, `stellar` CLI, npm packages of `tools/cli`
- `Documentation`
- `Testing`

## Checklist

> Before a new release, perform the following tasks

- Code: update `CONTRACT_VERSION` in `contracts/cmtat-token/src/storage.rs`, and with it:
  - `version` in the `Cargo.toml` of each crate under `contracts/` and `crates/`, and `Cargo.lock`
  - the CLI version in `tools/cli/package.json` and `tools/cli/package-lock.json`
  - the version printed by the CLI, in `tools/cli/src/index.ts`
  - the implementation version quoted in `docs/equivalency-assessment.md`
- Do not change `STORAGE_VERSION`: it labels the storage layout, not the release
- Run the formatter, the linter, the tests and the register checks, all wrapped by one script

```bash
./scripts/check.sh
```

- Documentation
  - If an exported function changed, update [docs/conformance.md](./docs/conformance.md) and regenerate [docs/abi](./docs/abi) with `./scripts/variant-abi-status.sh --bless`
  - If the wasm changed, record new testnet runs in [tools/cli/runs](./tools/cli/runs)
  - Update changelog, and replace `Unreleased` with the release date
  - Update the version and the date on the three cover pages in [docs/specification](./docs/specification)
  - Build the PDF versions of the documentation with the script below, and commit them before creating the tag. Their links work once the tag is on GitHub. The steps are in [docs/script/README.md](./docs/script/README.md)

```bash
./docs/script/build_specification_pdf.sh --covers v0.1.0
```

## 0.1.0 - 2026-12-30

### Summary

First version of CMTAT for Stellar / Soroban, written in Rust against the CMTAT Framework Functional Specifications (June 2026). It has not been audited, and the CMTA Technical Committee has not yet reviewed it.

### Added

- Token, built from one core library (`cmtat-token`) and deployed as one of three variants:
  - `cmtat-token-light`: SEP-41 interface, mint and burn, pause, irreversible deactivation, address freeze, role-based access control, `token_id` and `terms`
  - `cmtat-token-standard`: Light plus partial freeze, forced transfer, wallet recovery, document forwarding, metadata and the rule engine
  - `cmtat-token-standard-debt`: Standard plus debt information and credit events
- Companion contracts, deployed beside the token:
  - `snapshot-engine`: scheduled snapshots of balances and total supply
  - `rule-engine`: registry of the rules consulted on transfer, mint and burn
  - `rule-whitelist`: whitelist rule
  - `rule-conditional-transfer`: transfer requests approved or rejected by the issuer
  - `distribution-vault`: income distribution in a settlement asset, based on snapshots
  - `document-registry`: ERC-1643 documents
  - `p55-adapter`: external role provider through `permission55`
- `cmtat-types`: types and interfaces shared between the contracts
- `tools/cli`: command-line tool for test scenarios and deployment maintenance

### Dependencies

- `soroban-sdk` 28
- Rust 1.97.1 and `stellar` CLI 28.1.0, both pinned so that the wasm can be reproduced
- `@stellar/stellar-sdk` 16.4.1 for `tools/cli`

### Documentation

- Conformance register, divergences from CMTAT Solidity, open questions for CMTA, equivalency assessment, T-REX compatibility, security notes and operator runbook, in [docs](./docs)
- Section of the equivalency assessment that proposes improvements to the CMTA standard and to its assessment template, in [docs/equivalency-assessment.md](./docs/equivalency-assessment.md)
- CMTA's assessment template as a git submodule, in `lib/CMTAT-equivalency-assessment`; no build or test needs it
- Diagrams of the architecture, the token variants, a transfer, conditional transfers, distributions, role checks, snapshots, deactivation and how the contracts are linked
- State diagrams of a distribution, a holder's share, a snapshot, a transfer request and its approvals, with a table of what each call does in each state of a distribution, in [docs/conformance.md](./docs/conformance.md)
- Notice at the top of the README and in its new Security section that the project has not been audited
- List of related CMTA projects and of the CMTAT versions for other platforms, in the README
- Feature overview in the README, with the variants that have each feature
- Table in the README to choose a variant by type of instrument
- Tables of the roles and the functions each one can call, for the token and the other contracts, in [docs/roles-and-operations.md](./docs/roles-and-operations.md)
- Table of the operations that work when the token is paused or deactivated, or an address is frozen, in the same file
- Deployment guide in [docs/deployment.md](./docs/deployment.md), with an example script, `scripts/examples/deploy-token.sh`, that deploys and connects the contracts on a local network by default, on testnet, or on mainnet after a typed confirmation
- Overview of the design in [docs/README.md](./docs/README.md): differences from CMTAT Solidity, the Ethereum standards and what corresponds to them, the modules, the checks of a transfer, and why OpenZeppelin's library is not a dependency
- PDF versions of the documentation, an overview made from the README, a specification made from `docs/README.md` and the equivalency assessment, with their cover pages, in [docs/specification](./docs/specification), and the script that builds them, in [docs/script](./docs/script)
- Contribution rules in [CONTRIBUTING.md](./CONTRIBUTING.md), and a guide for coding agents in `CLAUDE.md` and `AGENTS.md` (identical files)

### Testing

- Conformance tests written from the specification, a port of the CMTAT Solidity test suite, and unit tests
- Test that an address stays frozen after its freeze entry is archived: transfers from it, to it, and by it as a delegate are still refused
- Recorded testnet runs of the `happy-path` and `roles` scenarios on the three token variants
