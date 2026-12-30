# CMTAT-Stellar documentation

This page explains how CMTAT-Stellar works, for a reader who knows tokens but not this repository. It plays the role that [`doc/README.md`](https://github.com/CMTA/CMTAT/blob/v3.3.0-rc3/doc/README.md) plays in CMTAT Solidity: an overview of the design, with links to the page that holds each detail.

The [README](../README.md) at the root introduces the project, helps to choose a variant, and explains how to build and test.

PDF versions are available: [CMTATStellarSpecificationV0.1.0.pdf](./specification/CMTATStellarSpecificationV0.1.0.pdf) for this page, [CMTATStellarOverviewV0.1.0.pdf](./specification/CMTATStellarOverviewV0.1.0.pdf) for the README, and [CMTATStellarAssessmentV0.1.0.pdf](./specification/CMTATStellarAssessmentV0.1.0.pdf) for the equivalency assessment.

> **Note:** This project has not undergone an audit and is provided as-is without any warranties.

## Table of contents

- [Where to start](#where-to-start)
- [Introduction](#introduction)
- [For readers who know CMTAT Solidity](#for-readers-who-know-cmtat-solidity)
- [Standards](#standards)
- [Relationship with the OpenZeppelin library](#relationship-with-the-openzeppelin-library)
- [Architecture](#architecture)
- [Access control](#access-control)
- [Transfers and restrictions](#transfers-and-restrictions)
- [Creating and cancelling tokens](#creating-and-cancelling-tokens)
- [Pause and deactivation](#pause-and-deactivation)
- [Snapshots and income distribution](#snapshots-and-income-distribution)
- [Storage and archival](#storage-and-archival)
- [Deployment and upgrade](#deployment-and-upgrade)
- [Security](#security)
- [All documents](#all-documents)

## Where to start

Each reader needs a different page first:

| You are | Start with | Then |
| --- | --- | --- |
| An issuer choosing a token | [Choosing a variant](../README.md#choosing-a-variant) | [roles-and-operations.md](./roles-and-operations.md) |
| An operator of a deployed token | [runbook.md](./runbook.md) | [deployment.md](./deployment.md) |
| An assessor | [conformance.md](./conformance.md) | [equivalency-assessment.md](./equivalency-assessment.md) |
| A security auditor | [security-notes.md](./security-notes.md) | [reference-divergence.md](./reference-divergence.md) |
| An integrator (wallet, exchange, indexer) | [abi/](./abi/) | [trex-compatibility.md](./trex-compatibility.md) |
| A contributor | [CONTRIBUTING.md](../CONTRIBUTING.md) | [reference-checkouts.md](./reference-checkouts.md) |

## Introduction

CMTAT is a framework of the Capital Markets and Technology Association (CMTA) for tokenizing financial instruments, such as shares, bonds and structured products. Its functional specification is written for any blockchain. CMTA's reference implementation is in Solidity, for Ethereum and compatible chains.

This repository implements the same specification on Stellar, as Soroban smart contracts written in Rust. The CMTA Technical Committee has not reviewed it yet.

A regular Stellar token lets any holder transfer freely. CMTAT adds what a regulated instrument needs: the issuer can pause transfers, freeze an address, restrict who may hold the token, or carry out a court order. The [feature table](../README.md#what-is-cmtat-stellar) lists each feature and the variants that have it.

Three sources decide the behaviour, in this order:

1. **The specification**, whose 42 items are the acceptance criterion.
2. **CMTAT Solidity**, where the specification is silent or ambiguous.
3. **SEP-41**, Stellar's token interface, whose function signatures and events are kept exactly.

## For readers who know CMTAT Solidity

The concepts are the same, and most function names are the Solidity ones written in snake case. These are the differences to know first. [reference-divergence.md](./reference-divergence.md) records every one, with its reason. Identifiers such as D-17 refer to its entries.

| Topic | CMTAT Solidity | CMTAT-Stellar |
| --- | --- | --- |
| Code reuse | Inheritance between modules | One library, `cmtat-token`, built into three variants |
| Base library | OpenZeppelin Contracts | `soroban-sdk` only, see [below](#relationship-with-the-openzeppelin-library) |
| Caller | `msg.sender` | An address passed as an argument, which must authorise the call |
| Burn by the issuer | `burn(account, value)` | `issuer_burn`, because SEP-41 reserves `burn` for the holder (D-17) |
| Forced burn | On Standard, a forced transfer to the zero address | `forced_burn` in every variant: Stellar has no zero address (D-2) |
| Forced operations | Require the administrator role | Have a role of their own, `forced_transfer` (D-18) |
| Rules and forced transfers | The rules are not called | The rules are informed, and cannot refuse (D-24) |
| Allowance | Never expires | Carries an expiry ledger (D-5) |
| Upgrade | Through a proxy, on the upgradeable variants | Built into the ledger, on every variant, until deactivation (D-6) |
| Unused data | Stays available | Is archived, and must be renewed or restored, see [below](#storage-and-archival) |
| Cross-chain transfers | ERC-7802 and Chainlink CCIP | Not available (D-63) |

## Standards

On Stellar the token interface is SEP-41. The Ethereum standards that CMTAT Solidity implements are listed here with what corresponds to them. A Rust contract cannot implement a Solidity interface, so "same functions" means the same names and purpose, not binary compatibility.

| Standard | Subject | In CMTAT-Stellar |
| --- | --- | --- |
| [SEP-41](https://github.com/stellar/stellar-protocol/blob/master/ecosystem/sep-0041.md) | Stellar token interface | Every function and event. `burn` and `burn_from` are restricted (D-14 and D-4) |
| ERC-3643 (T-REX) | Regulated token | Names and arguments shared with OpenZeppelin's RWA token, without on-chain identity: [trex-compatibility.md](./trex-compatibility.md) |
| ERC-7551 | German crypto securities | Most functions, on Standard and Standard+Debt. Conformance is not claimed: [comparison](../README.md#compared-with-t-rex-and-erc-7551) |
| ERC-7943 (uRWA) | Regulated asset | Similar checks: `can_send`, `can_receive`, `can_transfer` |
| ERC-1404 | Transfer restriction codes | Not available: a rule answers yes or no (D-25) |
| ERC-1643 | Documents | `document-registry`, on Standard and Standard+Debt |
| ERC-8343 | Contract deactivation | Same behaviour for forced operations, which remain available (D-7) |
| ERC-7802 | Cross-chain mint and burn | Not available (D-63) |
| ERC-2771 and ERC-2612 | Transactions paid or submitted by a third party | Not implemented. Stellar has fee sponsorship and signed authorisations for similar needs |

## Relationship with the OpenZeppelin library

**No OpenZeppelin crate is a dependency of these contracts.** OpenZeppelin publishes [`stellar-contracts`](https://github.com/OpenZeppelin/stellar-contracts), a Rust library for Soroban. This project uses it as a model for how to write contracts, and stays close to its interfaces, without linking to it.

CMTAT Solidity makes the opposite choice: it inherits OpenZeppelin Contracts for its ERC-20 base and its access control. This section explains why the Stellar version differs. It was written against release v0.8.0 of 20 October 2026 (`ddc327e`).

### What is taken from it

- **Code, adapted:** role management, the storage of documents, the ownership handover, wallet recovery and the shape of the compliance calls. Each file names its source, and [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md) lists them all with OpenZeppelin's MIT licence.
- **Interface:** where the token shares a function or an event with OpenZeppelin's RWA token, it keeps the same names, argument order and event data, except where SEP-41 governs. Tools written for T-REX on Stellar therefore need fewer changes.
- **Error numbers:** the token uses OpenZeppelin's number where both have the same error (D-50).

### Why the basic token is not used

OpenZeppelin's basic fungible token is the equivalent of an ERC-20. It could serve as a base: nothing in it prevents that. It was not chosen because the part it would replace is small, and because several of its choices differ from what CMTAT needs:

| Topic | OpenZeppelin basic token | CMTAT-Stellar | Why it matters |
| --- | --- | --- | --- |
| Allowances | Temporary storage: deleted at expiry, with a maximum duration set by the network | Persistent storage, expiry checked in code, no maximum | A long-standing approval, for example to a trading venue, can be restored after a period without use (D-5) |
| Life of a balance entry | Extended to 30 days when used | Extended to 120 days when used, once less than 90 remain | Balances of inactive holders are archived later |
| Snapshots | No call when a balance changes | The snapshot engine receives the balances and the supply from before the change | Dividends are computed from these records |
| Holder's `burn` | Open to every holder | Refused unless the issuer allows it | CMTAT Solidity's rule (D-14) |
| Total supply | Optional extension | Always present | Mandatory in the specification (item 1) |
| Error codes | Chosen by the library | Chosen by the token | Here a code is permanent, and each contract has its own numbered range (D-50) |

Reuse would replace only the reading and writing of balances and supply. The checks that run before a transfer, and every CMTAT feature, would stay in this repository.

### Why the RWA token is not used

OpenZeppelin's RWA token follows T-REX (ERC-3643). Its design differs from CMTAT's on points that the specification fixes:

| Topic | OpenZeppelin RWA token | CMTAT-Stellar |
| --- | --- | --- |
| Required contracts | An identity verifier and a compliance contract: transfers fail without them | None: the token works alone |
| Forced transfer | Refused if the recipient's identity is not verified | No identity check |
| Partial freeze | At most the holder's balance | May exceed the balance, and the active balance is then zero, as in CMTAT Solidity (D-2) |
| Mint while paused | Refused | The issuer chooses at deployment (D-12) |
| Deactivation | Not available | Mandatory (item 9) |
| Holder's `burn` and `burn_from` | Not available | Present, as SEP-41 requires |

[trex-compatibility.md](./trex-compatibility.md) compares the two tokens function by function.

### Why access control is adapted

Role management is the module closest to what the token needs, so its functions and events are kept. Three points required changes to the code:

- a role name that no function checks is refused, where the library accepts the grant;
- an external role provider can replace the token's own roles (D-11);
- a pending change of administrator is not kept in temporary storage, which this contract never uses.

`contracts/cmtat-token/src/access.rs` lists every change.

### What this choice costs

- **More code to audit.** Balances and allowances are this project's own code. OpenZeppelin's audits do not cover them, nor the adapted files.
- **Fixes are carried over by hand.** Each new OpenZeppelin release has to be compared with the adapted files, and any correction copied.

In return, the behaviour, the storage layout and the error codes change only when this project changes them, and `soroban-sdk` is the only external library that the contracts use.

### When to reconsider

The choice is made crate by crate, and can be reviewed when OpenZeppelin publishes a release or if an auditor or CMTA asks for a standard base. A change of the balance or allowance code has to happen **before the first production token**: the library uses other storage keys, so an existing token could not read its balances after such an upgrade.

## Architecture

The token works alone. The other contracts are optional, and the issuer deploys and attaches each one. The [architecture diagram](../README.md#architecture) shows the calls between them.

### Variants

The three variants are built from the same code. Each one keeps everything the row above it has.

| Variant | Closest CMTAT Solidity deployment | Adds |
| --- | --- | --- |
| Light | `CMTATStandaloneLight` | SEP-41, mint and burn, pause, deactivation, address freeze, roles |
| Standard | `CMTATStandardStandalone` | Partial freeze, forced transfer, recovery, transfer rules, documents, metadata |
| Standard+Debt | None: Solidity has no variant with both | Debt information and credit events |

Unlike in CMTAT Solidity, every variant can use a snapshot engine (D-58).

### Modules of the token

All modules are in `contracts/cmtat-token/src/`. The Solidity names are those of release v3.3.0-rc3.

| Module | Purpose | CMTAT Solidity module | Variants |
| --- | --- | --- | --- |
| `sep41.rs`, `balance.rs`, `allowance.rs` | Token interface, balances, allowances | `ERC20BaseModule` | All |
| `issuance.rs` | Mint and burn | `ERC20MintModule`, `ERC20BurnModule` | All |
| `pause.rs`, `deactivate.rs` | Pause and deactivation | `PauseModule` | All |
| `freeze.rs` | Address freeze | `EnforcementModule` | All |
| `partial_freeze.rs` | Partial freeze | `ERC20EnforcementModule` | Standard, Standard+Debt |
| `forced.rs` | Forced transfer, forced burn, recovery | `ERC20EnforcementModule` | Forced burn: all. The rest: Standard, Standard+Debt |
| `validate.rs`, `preflight.rs` | Checks before an operation, and their read-only form | `ValidationModule`, `ValidationModuleCore` | All |
| `rule_engine.rs` | Calls to the rule engine | `ValidationModuleRuleEngine` | Standard, Standard+Debt |
| `snapshot_engine.rs` | Calls to the snapshot engine | `SnapshotEngineModule` | All |
| `attributes.rs` | Name, symbol, identifier, terms, metadata | `TokenAttributeModule`, `ExtraInformationModule` | All, metadata excepted on Light |
| `documents.rs` | Calls to the document registry | `DocumentERC1643Module` | Standard, Standard+Debt |
| `debt.rs` | Debt information and credit events | `DebtModule` | Standard+Debt |
| `access.rs`, `auth.rs` | Roles and authorisation | `AccessControlModule` | All |

### Contracts beside the token

CMTAT Solidity calls these *engines*. Each one is deployed separately.

| Contract | Purpose | CMTA equivalent |
| --- | --- | --- |
| `snapshot-engine` | Records balances and supply at a date | [SnapshotEngine](https://github.com/CMTA/SnapshotEngine) |
| `rule-engine` | Asks a list of rules whether an operation is allowed | [RuleEngine](https://github.com/CMTA/RuleEngine) |
| `rule-whitelist` | Rule: only listed addresses | [Rules](https://github.com/CMTA/Rules) |
| `rule-conditional-transfer` | Rule: the issuer approves each transfer | [Rules](https://github.com/CMTA/Rules) |
| `distribution-vault` | Pays dividends or coupons from a snapshot | [IncomeVault](https://github.com/CMTA/IncomeVault) |
| `document-registry` | Holds the token's documents | In the token itself, in CMTAT Solidity v3.3 |
| `p55-adapter` | Takes the roles from an external provider, `permission55` | None |

## Access control

Each operation has its own role, so an issuer can separate duties: one address mints, another freezes, a third carries out forced transfers.

- **The admin** is one address, set at deployment. It holds every role, and hands over in two steps.
- **Roles** are granted and revoked on the token.
- **A role provider** is optional. Once attached, it replaces the token's own roles (D-11).

[roles-and-operations.md](./roles-and-operations.md) lists the functions of each role, for the token and for the other contracts.

## Transfers and restrictions

A holder's transfer passes the checks below in this order. The first one that fails stops the whole transaction.

```mermaid
flowchart TD
    A["transfer(from, to, amount)"] --> B["1: partially frozen tokens<br/>are not used"]
    B --> C["2: token not deactivated"]
    C --> D["3: token not paused"]
    D --> E["4: sender and recipient not frozen"]
    E --> F["5: rule engine accepts<br/>(if attached), and is informed"]
    F --> H["6: balance is sufficient"]
    H --> G["snapshot recorded,<br/>balances updated"]
```

- `transfer_from` also refuses a frozen spender, and then uses the allowance.
- Checks 1 and 5 do not exist on Light, which has no partial freeze and no rule engine.
- `can_transfer` and `can_transfer_from` run checks 1 to 5 without moving tokens. They do not confirm that the balance or the allowance is sufficient.
- A **forced transfer** skips checks 1 to 5. The tokens partially frozen are released as needed, and the rules are informed.

[conformance.md](./conformance.md#the-compliance-stack-contract-by-contract) has the sequence of calls between the contracts, and the states of a conditional transfer.

## Creating and cancelling tokens

Several functions cancel tokens, because the specification separates who decides and why.

| Function | Who can call it | On a frozen address |
| --- | --- | --- |
| `mint`, `batch_mint` | `minter` | Refused |
| `issuer_burn`, `batch_burn` | `burner` | Refused |
| `burn_and_mint` | `burner` and `minter` | Refused |
| `burn_from` | `burner_from`, within the holder's allowance | Refused |
| `burn` | The holder, if the issuer allows it | Refused |
| `forced_burn` | `forced_transfer` | Accepted, and required on Light |

Whether a pause also stops mint and the issuer's burns is chosen at deployment. The [table of operations by state](./roles-and-operations.md#operations-by-state-of-the-token) gives the full picture.

## Pause and deactivation

- **Pause** stops transfers until `unpause`.
- **Deactivation** is final and requires a prior pause. It stops transfers, mint, burn and upgrades. Forced operations remain available, as in CMTAT Solidity. Whether the specification accepts this is a question open with CMTA ([open-questions.md](./open-questions.md)).

The runbook has a [state diagram](./runbook.md#deactivation-requires-a-prior-pause-and-cannot-be-undone).

## Snapshots and income distribution

The issuer schedules a snapshot for a date. From that date, the snapshot engine can give each holder's balance and the total supply at that moment. The distribution vault uses them to divide a dividend or a coupon, paid in a token that the issuer chooses.

A holder's share is computed on the whole supply. The share of an excluded holder stays in the vault, and the issuer can take it back once the claim deadline has passed.

[conformance.md](./conformance.md#states-of-a-distribution) has the states of a distribution.

## Storage and archival

An operator has a task here that does not exist on Ethereum: keeping the contracts alive. On Stellar, stored data and contract code have a limited life. Data that is not renewed is archived: it is not lost, but it must be restored before a transaction can use it.

- **Balances** are extended when they are used, and restored on next use otherwise.
- **A freeze still applies** once archived: it continues to block transfers.
- **Contract code** is never extended by the contracts themselves. The operator does it with `cmtat-cli refresh`.

The [runbook](./runbook.md) explains what to renew and how often.

## Deployment and upgrade

- [deployment.md](./deployment.md) explains each step, with an example script for a local network.
- Four settings can never change: `decimals`, `pause_affects_mint`, `pause_affects_burn` and `allow_self_burn`.
- The admin can replace the code of the token, which keeps its address and balances. There is no delay, and it is no longer possible after deactivation.
- The other contracts cannot be upgraded. They are replaced by a new deployment.
- Read [section 2b of the runbook](./runbook.md#2b-swapping-a-token-between-variants--read-before-you-do-it) before changing variant.

## Security

No audit has been performed. [security-notes.md](./security-notes.md) lists the trust assumptions, the accepted risks and what has been checked. To report a vulnerability, see [SECURITY.md](../SECURITY.md).

## All documents

Every page of this folder, with what it holds.

| Document | Content |
| --- | --- |
| [conformance.md](./conformance.md) | Each item of the specification, its tests and its status |
| [equivalency-assessment.md](./equivalency-assessment.md) | CMTA's assessment template, filled in, with proposals for the CMTA standard |
| [reference-divergence.md](./reference-divergence.md) | Each difference from CMTAT Solidity, with its reason. |
| [open-questions.md](./open-questions.md) | Questions that only CMTA can answer |
| [trex-compatibility.md](./trex-compatibility.md) | Comparison with OpenZeppelin's RWA token |
| [roles-and-operations.md](./roles-and-operations.md) | Roles, and operations by state of the token |
| [deployment.md](./deployment.md) | How to deploy |
| [runbook.md](./runbook.md) | How to operate a deployed token |
| [security-notes.md](./security-notes.md) | Trust assumptions, risks and residuals |
| [reference-tests.md](./reference-tests.md) | The port of the CMTAT Solidity tests |
| [reference-checkouts.md](./reference-checkouts.md) | The exact version of each source cited |
| [abi/](./abi/) | Exported interface of each contract |
