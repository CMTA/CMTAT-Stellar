# Deployment

How to deploy a token and the contracts beside it. The first part runs an
example on a local network. The second part gives the same steps by hand, and the
last one lists what a real deployment needs beyond the example.

## What you need

- The `stellar` CLI, exactly at the version in `scripts/stellar-cli-pin.sh`, and
  the Rust toolchain in `rust-toolchain.toml`
- `jq` and `python3`
- Docker, for the local network

## Run the example

Build the contracts, start a local network, and deploy:

```sh
./scripts/build-wasm.sh
stellar container start local
./scripts/examples/deploy-token.sh > target/deployment.json
```

The network can take up to a minute to start. Until it is ready, the script stops
with "no local network". `stellar container stop local` stops the network, and
everything on it is lost.

`scripts/examples/deploy-token.sh` deploys the contracts, connects them, reads
each link back, and prints the addresses as JSON. It uses an identity named
`cmtat-example`, which it creates in your stellar CLI configuration the first
time.

| Option | Default | Use |
| --- | --- | --- |
| `--network` | `local` | `local` or `testnet`. The script refuses any other network |
| `--config` | `scripts/examples/token.example.json` | The settings of the token |
| `--source` | `cmtat-example` | The stellar CLI identity that deploys and owns every contract |

## Settings

Copy `scripts/examples/token.example.json` and edit the copy. Every setting is
required.

| Setting | Meaning | Can it change later? |
| --- | --- | --- |
| `variant` | `light`, `standard` or `standard-debt`. The README has a table to choose one | Yes, by an upgrade. Read `docs/runbook.md`, section 2b on swapping variants |
| `name`, `symbol` | Name and symbol of the token | Yes, by the admin |
| `decimals` | Number of decimals, from 0 to 18 | **No** |
| `token_id` | Security identifier, such as an ISIN | Yes, with the `extra_information` role |
| `pause_affects_mint` | Whether a pause also stops minting | **No** |
| `pause_affects_burn` | Whether a pause also stops the issuer's burns | **No** |
| `allow_self_burn` | Whether every holder can burn its own tokens. Read `docs/runbook.md`, section 4, before choosing `true` | **No** |
| `contracts` | The optional contracts to deploy, from the list below | Yes |

| Entry in `contracts` | What it adds | Condition |
| --- | --- | --- |
| `rule-whitelist` | Transfers only between listed addresses | Not on Light |
| `rule-conditional-transfer` | Transfers only with the issuer's approval | Not on Light |
| `document-registry` | Legal documents | Not on Light |
| `snapshot-engine` | Balances at a date | None |
| `distribution-vault` | Dividends and coupons | Needs `snapshot-engine` |

The rule engine is deployed whenever a rule is listed.

## The steps by hand

These commands do what the script does for a Standard token with a whitelist.
They use the identity `cmtat-example` on the local network. Two details of the
stellar CLI matter here:

- An optional address, such as `--engine` in step 2, is a JSON string, so it
  needs its own quotes.
- `--instruction-leeway` adds a margin to the simulated computing budget. Without
  it, a deployment can fail with "operation instructions exceeds amount
  specified".

**1. Prepare the account and deploy the token.**

```sh
stellar keys generate cmtat-example
stellar keys fund cmtat-example --network local
OWNER=$(stellar keys address cmtat-example)
WASM=target/wasm32v1-none/release

TOKEN=$(stellar contract deploy \
  --wasm $WASM/cmtat_token_standard.wasm \
  --instruction-leeway 5000000 \
  --source-account cmtat-example --network local -- \
  --owner $OWNER \
  --attributes '{"name":"Example Share","symbol":"EXS","decimals":0,"token_id":"CH0000000000"}' \
  --config '{"pause_affects_mint":false,"pause_affects_burn":false,"allow_self_burn":false}')
```

**2. Deploy the rule engine and link it with the token.**

```sh
ENGINE=$(stellar contract deploy --wasm $WASM/rule_engine.wasm \
  --instruction-leeway 5000000 \
  --source-account cmtat-example --network local -- --owner $OWNER)

stellar contract invoke --id $ENGINE \
  --source-account cmtat-example --network local -- \
  bind_token --caller $OWNER --token $TOKEN

stellar contract invoke --id $TOKEN \
  --source-account cmtat-example --network local -- \
  set_rule_engine --caller $OWNER --engine "\"$ENGINE\""
```

**3. Deploy the whitelist, then register it.** Keep this order: a registered rule
without an executor stops every transfer. A rule that is not registered is never
applied.

```sh
RULE=$(stellar contract deploy --wasm $WASM/rule_whitelist.wasm \
  --instruction-leeway 5000000 \
  --source-account cmtat-example --network local -- --owner $OWNER)

stellar contract invoke --id $RULE \
  --source-account cmtat-example --network local -- \
  bind_executor --caller $OWNER --executor $ENGINE

stellar contract invoke --id $ENGINE \
  --source-account cmtat-example --network local -- \
  add_rule --caller $OWNER --rule $RULE
```

**4. Add the other contracts.** Each is deployed like the rule engine. This table
gives the constructor arguments that differ, and the call that links the
contract to the token.

| Contract | Constructor arguments | Call on the token |
| --- | --- | --- |
| `document_registry` | `--owner` | `set_document_registry --caller $OWNER --registry '"<address>"'` |
| `snapshot_engine` | `--owner`, `--token $TOKEN` | `set_snapshot_engine --caller $OWNER --engine '"<address>"'` |
| `distribution_vault` | `--owner`, `--snapshot_engine <address>` | None |

Attach the snapshot engine before the first mint. Without it the token works
normally, but records nothing for later snapshots.

**5. Check that the whitelist works.** Add an investor to the list, mint 100
tokens to it, and read its balance:

```sh
stellar keys generate cmtat-investor
INVESTOR=$(stellar keys address cmtat-investor)

stellar contract invoke --id $RULE \
  --source-account cmtat-example --network local -- \
  add_to_whitelist --caller $OWNER --accounts "[\"$INVESTOR\"]"

stellar contract invoke --id $TOKEN \
  --source-account cmtat-example --network local -- \
  mint --to $INVESTOR --amount 100 --operator $OWNER

stellar contract invoke --id $TOKEN \
  --source-account cmtat-example --network local -- \
  balance --id $INVESTOR
```

The last command prints `"100"`. A mint to an address that is not on the list is
refused.

## Before a real deployment

The example is for test networks. This project has not been audited. A real
deployment also needs:

- **Separate keys.** In the example, one key owns every contract and holds every
  role. Give the roles to different addresses with `grant_role`, and protect the
  admin key. The contracts beside the token need a role provider for this:
  `docs/roles-and-operations.md` lists the roles.
- **Verified code.** Deploy from a clean build of a known commit, and compare the
  wasm hashes. `docs/runbook.md`, under "Permanent only for a contract deployed
  from a wasm hash", explains how to read the hash of a deployed contract.
- **Regular refresh.** Contracts and their code expire on Stellar if nobody
  extends them. On testnet, new code lasts 7 days. Run `cmtat-cli refresh` after
  the deployment and on a schedule, and name the distribution vault with
  `--contract`. `docs/runbook.md` explains it under "Keep the contracts alive at
  all".
- **A recorded legal basis**, if holders can burn their own tokens. See "Self-burn
  needs a recorded legal basis" in `docs/runbook.md`.
