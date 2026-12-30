# Roles and operations

This file is for issuers and operators. It lists which role can call which
function, and which operations work when the token is paused, deactivated or an
address is frozen. The reasons behind the design are in `docs/reference-divergence.md`,
whose entry D-11 (role providers) has a diagram of a role check.

## Roles of the token

Views are public, and are not listed. "Standard+" means the Standard and
Standard+Debt variants.

| Role | Functions it can call | Variants |
| --- | --- | --- |
| `minter` | `mint`, `batch_mint`, `batch_transfer` (from its own balance) | All |
| `burner` | `issuer_burn`, `batch_burn` | All |
| `minter` and `burner`, both | `burn_and_mint` | All |
| `burner_from` | `burn_from`, within the allowance the holder gave | All |
| `burner_self` | `burn`, on its own tokens. With `allow_self_burn`, every holder can | All |
| `pauser` | `pause`, `unpause` | All |
| `enforcer` | `set_address_frozen`, `batch_set_address_frozen` | All |
| `erc20_enforcer` | `freeze_partial_tokens`, `unfreeze_partial_tokens`, their batch forms, `set_frozen_tokens` | Standard+ |
| `forced_transfer` | `forced_burn` | All |
| `forced_transfer` | `forced_transfer`, `batch_forced_transfer`, `recover_balance` (also needs `enforcer` if the old address is frozen) | Standard+ |
| `snapshooter` | `set_snapshot_engine` | All |
| `extra_information` | `set_token_id`, `set_terms` | All |
| `extra_information` | `set_information`, `set_meta_data`, `set_terms_document` | Standard+ |
| `document` | `set_document`, `remove_document` | Standard+ |
| `rule_engine_manager` | `set_rule_engine` | Standard+ |
| `debt` | `set_debt`, `set_debt_instrument`, `set_credit_events` | Standard+Debt |

## The admin

The admin is one address, set at deployment. It is not a role that can be
granted.

- **Without a role provider**, the admin holds every role above.
- **With a role provider**, roles come from the provider, and an account that
  holds `ADMIN` there has every role. The admin address keeps only the functions
  in the second row below.

| Who | Functions |
| --- | --- |
| The admin, or `ADMIN` at the role provider | `set_name`, `set_symbol`, `deactivate_contract`, `set_document_registry` (Standard+) |
| The admin address only | `upgrade`, `set_role_provider`, `transfer_admin_role`, `renounce_admin` |
| The admin address only, without a role provider | `set_role_admin` |
| The admin, or a holder of the role's own admin role, without a role provider | `grant_role`, `revoke_role` |

An account can give up its own role with `renounce_role`. The new admin accepts
the handover with `accept_admin_transfer`.

## Roles of the other contracts

Each contract checks roles against its own owner and role provider, not against
the token's grants. Without a role provider, the owner holds every role of the
contract. These contracts have no `grant_role`: to give a role to another
address, attach a role provider.

The two rules take their role provider at deployment only, and their owner
cannot change. On the four other contracts in the table, the owner can change
the provider with `set_role_provider`, and hand over with `transfer_ownership`.

| Contract | Role | Functions |
| --- | --- | --- |
| `snapshot-engine` | `SNAPSHOOTER` | `schedule_snapshot`, `schedule_snapshot_not_optimized`, `reschedule_snapshot`, `unschedule_last_snapshot`, `unschedule_snapshot_unoptimized` |
| `snapshot-engine` | `ADMIN` | `set_max_pending_snapshots` |
| `rule-engine` | `COMPLIANCE_MANAGER` | `bind_token`, `unbind_token` |
| `rule-engine` | `RULES_MANAGER` | `add_rule`, `remove_rule`, `set_rules`, `clear_rules` |
| `rule-engine` | `ADMIN` | `set_max_rules` |
| `rule-whitelist` | `WHITELIST_ADD` | `add_to_whitelist` |
| `rule-whitelist` | `WHITELIST_REMOVE` | `remove_from_whitelist` |
| `rule-whitelist` | `ADMIN` | `set_allow_mint`, `set_allow_burn` |
| `rule-conditional-transfer` | `CONDITIONAL_TRANSFER_OPERATOR` | `approve_request`, `reject_request`, `approve_transfer`, `cancel_transfer_approval`, `reset_approval` |
| Both rules | `COMPLIANCE_MANAGER` | `bind_executor` |
| Both rules | `ADMIN` | `unbind_executor` |
| `document-registry` | `DOCUMENT` | `set_document`, `remove_document` |
| `document-registry` | `ADMIN` | `set_max_documents` |
| `distribution-vault` | `DISTRIBUTION_OPERATOR` | `create_distribution`, `schedule_distributions`, `unschedule_distributions`, `set_eligibility`, `open_claims`, `set_claim_deadline`, `distribute`, `distribute_best_effort` |
| `distribution-vault` | `DISTRIBUTION_DEPOSITOR` | `deposit` |
| `distribution-vault` | `DISTRIBUTION_WITHDRAW` | `reclaim` |
| `distribution-vault` | `PAUSER` | `pause`, `unpause` |

The token passes the caller on to the document registry, so an account that
manages documents needs the `document` role on the token and `DOCUMENT` on the
registry. A `DOCUMENT` holder can also write to the registry directly, without
the token's event.

## Operations by state of the token

✔ the operation works · ✘ it is refused · **Choice**: the issuer decides at
deployment, with `pause_affects_mint` or `pause_affects_burn`.

The caller still needs the role listed above. "Frozen address" means the sender,
the recipient or the holder whose tokens are burned.

| Operation | Paused | Deactivated | Frozen address | Takes partially frozen tokens | Transfer rules |
| --- | --- | --- | --- | --- | --- |
| `transfer`, `transfer_from`, `batch_transfer` | ✘ | ✘ | ✘ | ✘ | Checked |
| `approve`, above zero | ✘ | ✘ | ✘ | Not applicable | Not checked |
| `approve`, to zero | ✔ | ✔ | ✔ | Not applicable | Not checked |
| `mint`, `batch_mint` | Choice | ✘ | ✘ | Not applicable | Checked |
| `issuer_burn`, `batch_burn` | Choice | ✘ | ✘ | ✘ | Checked |
| `burn`, `burn_from` | ✘ | ✘ | ✘ | ✘ | Checked |
| `forced_transfer`, `batch_forced_transfer`, `recover_balance` | ✔ | ✔ | ✔ | ✔ | Informed only |
| `forced_burn` | ✔ | ✔ | ✔, required on Light | ✔ | Informed only |
| Freeze and unfreeze, of an address or of tokens | ✔ | ✔ | ✔ | Not applicable | Not checked |
| `upgrade` | ✔ | ✘ | Not applicable | Not applicable | Not checked |

- `burn_and_mint` follows the rows of `issuer_burn` and `mint` together.
- `transfer_from` and `approve` are also refused when the spender is frozen.
  `burn_from` checks only the holder.
- Partial freeze and transfer rules exist on Standard and Standard+Debt only.
- "Informed only" means that the rules are told about the operation, but cannot
  refuse it.
- Deactivation requires a prior pause and is final: `unpause` is then refused.

The pause of the distribution vault is separate from the token's. It stops
`claim`, `distribute`, `distribute_best_effort`, `reclaim`, `open_claims` and
`set_claim_deadline`, and nothing on the token.

`docs/conformance.md` has the state diagrams of a distribution, a holder's
share, a snapshot and a conditional transfer. The diagram for the token's pause
and deactivation is in `docs/runbook.md` §4.
