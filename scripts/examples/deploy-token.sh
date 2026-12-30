#!/usr/bin/env bash
# Example: deploy a CMTAT token and the contracts beside it, and connect them.
#
#   ./scripts/examples/deploy-token.sh                     local network
#   ./scripts/examples/deploy-token.sh --network testnet
#   ./scripts/examples/deploy-token.sh --config my-token.json --source my-key
#   ./scripts/examples/deploy-token.sh --network mainnet --config my-token.json
#     asks for confirmation; reads the RPC server and the identity from .env
#
# The settings are read from a JSON file, `token.example.json` by default. The
# addresses are printed on stdout as JSON, and everything else goes to stderr, so
# `deploy-token.sh > target/deployment.json` keeps a record.
#
# This is an example: one key owns every contract and holds every role.
# `docs/deployment.md` explains each step, and what else a real deployment needs.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WASM_DIR="$ROOT/target/wasm32v1-none/release"

# Empty until the options are read: mainnet has no default for these.
CONFIG=""
NETWORK="local"
SOURCE=""
RPC_URL=""
ENV_FILE="$ROOT/.env"

usage() {
  cat >&2 <<'USAGE'
Usage: deploy-token.sh [--network local|testnet|mainnet] [--config FILE]
                       [--source NAME] [--rpc-url URL] [--env-file FILE]

  --network  local (default), testnet or mainnet; mainnet asks for confirmation
  --config   JSON settings; default scripts/examples/token.example.json
  --source   stellar CLI identity that deploys and owns the contracts;
             default cmtat-example, created if it does not exist
  --rpc-url  mainnet only: the RPC server to use
  --env-file mainnet only: file to read STELLAR_RPC_URL and CMTAT_SOURCE from;
             default .env at the root of the repository

On mainnet, --config is required, and the identity must exist and hold XLM. The
RPC server and the identity come from the options, else from the environment,
else from the file.
USAGE
}

fail() { echo "FAIL  $*" >&2; exit 1; }
step() { echo "==>   $*" >&2; }

while (( $# )); do
  case "$1" in
    --network|--config|--source|--rpc-url|--env-file)
      (( $# >= 2 )) || { usage; exit 2; }
      case "$1" in
        --network) NETWORK="$2" ;;
        --config) CONFIG="$2" ;;
        --source) SOURCE="$2" ;;
        --rpc-url) RPC_URL="$2" ;;
        --env-file) ENV_FILE="$2" ;;
      esac
      shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
done

case "$NETWORK" in
  local) PASSPHRASE="Standalone Network ; February 2017" ;;
  testnet) PASSPHRASE="Test SDF Network ; September 2015" ;;
  mainnet) PASSPHRASE="Public Global Stellar Network ; September 2015" ;;
  *) fail "network '$NETWORK': use local, testnet or mainnet" ;;
esac

# from_file NAME: the value of NAME in ENV_FILE, or nothing. The file is read as
# text and never executed.
from_file() {
  [[ -f "$ENV_FILE" ]] || return 0
  sed -n "s/^$1=//p" "$ENV_FILE" | tail -n 1 | tr -d '\r' |
    sed -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'\$/\1/"
}

# NET holds the options that select the network in every stellar command.
if [[ "$NETWORK" == "mainnet" ]]; then
  RPC_URL="${RPC_URL:-${STELLAR_RPC_URL:-$(from_file STELLAR_RPC_URL)}}"
  SOURCE="${SOURCE:-${CMTAT_SOURCE:-$(from_file CMTAT_SOURCE)}}"
  [[ -n "$RPC_URL" ]] || fail "mainnet needs an RPC server: set STELLAR_RPC_URL in $ENV_FILE, or use --rpc-url"
  [[ -n "$CONFIG" ]] || fail "mainnet needs your own settings: --config"
  [[ -n "$SOURCE" ]] || fail "mainnet needs an existing identity: set CMTAT_SOURCE in $ENV_FILE, or use --source"
  [[ -t 0 ]] || fail "mainnet needs a terminal, to ask for confirmation"
  # In the environment, because the URL can hold an API key, and the arguments of
  # a command are visible to every user of the machine.
  export STELLAR_RPC_URL="$RPC_URL" STELLAR_NETWORK_PASSPHRASE="$PASSPHRASE"
  unset STELLAR_NETWORK
  NET=()
else
  [[ -z "$RPC_URL" ]] || fail "--rpc-url is for mainnet only"
  unset STELLAR_RPC_URL STELLAR_NETWORK_PASSPHRASE
  NET=(--network "$NETWORK")
fi
CONFIG="${CONFIG:-$ROOT/scripts/examples/token.example.json}"
SOURCE="${SOURCE:-cmtat-example}"

# ---- Checks, before anything is sent ----------------------------------------

command -v jq >/dev/null || fail "jq is required"
# shellcheck source=scripts/stellar-cli-pin.sh
source "$ROOT/scripts/stellar-cli-pin.sh"
require_pinned_stellar_cli || exit 1

[[ -f "$CONFIG" ]] || fail "no settings file at $CONFIG"
# Every setting is required and none has a default: decimals and the three flags
# are fixed at deployment.
jq -e '
  (.variant | IN("light", "standard", "standard-debt")) and
  ([.attributes | .name, .symbol, .token_id] | all(type == "string")) and
  (.attributes.decimals | type == "number" and . == floor and . >= 0 and . <= 18) and
  ([.config | .pause_affects_mint, .pause_affects_burn, .allow_self_burn] | all(type == "boolean")) and
  (.contracts | type == "array" and all(type == "string"))
' "$CONFIG" >/dev/null || fail "$CONFIG: a setting is missing or has the wrong type (see token.example.json)"

VARIANT="$(jq -r .variant "$CONFIG")"
wants() { jq -e --arg c "$1" '.contracts | index($c) != null' "$CONFIG" >/dev/null; }

UNKNOWN="$(jq -r '.contracts - ["rule-whitelist", "rule-conditional-transfer",
  "document-registry", "snapshot-engine", "distribution-vault"] | join(", ")' "$CONFIG")"
[[ -z "$UNKNOWN" ]] || fail "unknown entry in contracts: $UNKNOWN"

RULES=()
for rule in rule-whitelist rule-conditional-transfer; do
  if wants "$rule"; then RULES+=("$rule"); fi
done

if [[ "$VARIANT" == "light" ]]; then
  (( ${#RULES[@]} == 0 )) || fail "Light cannot use transfer rules"
  ! wants document-registry || fail "Light cannot use the document registry"
fi
if wants distribution-vault && ! wants snapshot-engine; then
  fail "distribution-vault needs snapshot-engine"
fi

wasm() { echo "$WASM_DIR/${1//-/_}.wasm"; }
NEEDED=("cmtat-token-$VARIANT")
(( ${#RULES[@]} == 0 )) || NEEDED+=(rule-engine "${RULES[@]}")
for c in document-registry snapshot-engine distribution-vault; do
  if wants "$c"; then NEEDED+=("$c"); fi
done
for c in "${NEEDED[@]}"; do
  [[ -f "$(wasm "$c")" ]] || fail "$c is not built; run ./scripts/build-wasm.sh"
done

if ! stellar network health "${NET[@]}" >/dev/null 2>&1; then
  if [[ "$NETWORK" == "local" ]]; then
    fail "no local network; start one with: stellar container start local"
  fi
  fail "$NETWORK does not answer"
fi
# A network of the CLI can be redefined, and a URL can be the wrong one.
ACTUAL="$(stellar network info "${NET[@]}" --output json 2>/dev/null | jq -r .passphrase)" ||
  fail "cannot read which network the server is on"
[[ "$ACTUAL" == "$PASSPHRASE" ]] || fail "the server is on '$ACTUAL', not on $NETWORK"

# ---- The account that deploys -------------------------------------------------

# Shows what is about to be deployed, and stops unless the user types "mainnet".
confirm_mainnet() {
  local answer="" c
  {
    echo
    echo "MAINNET DEPLOYMENT. Transactions are final and cost real XLM."
    echo "This project has not been audited."
    echo
    echo "Owner and only admin: $OWNER ($SOURCE)"
    echo "Settings, from $CONFIG:"
    jq -M '{variant, attributes, config}' "$CONFIG"
    echo "Permanent once deployed: decimals, pause_affects_mint, pause_affects_burn,"
    echo "allow_self_burn."
    echo "Contracts, with the sha256 of each wasm file:"
    for c in "${NEEDED[@]}"; do
      echo "  $(sha256sum < "$(wasm "$c")" | cut -d' ' -f1)  $c"
    done
    echo
  } >&2
  read -r -p 'Type "mainnet" to deploy, anything else to stop: ' answer || true
  [[ "$answer" == "mainnet" ]] || fail "not confirmed; nothing was sent"
}

if [[ "$NETWORK" == "mainnet" ]]; then
  OWNER="$(stellar keys address "$SOURCE" 2>/dev/null)" ||
    fail "no identity named $SOURCE in the stellar CLI"
  stellar ledger entry fetch account --account "$OWNER" --output json 2>/dev/null |
    jq -e '.entries | length > 0' >/dev/null ||
    fail "cannot find the account $OWNER on mainnet; it must exist and hold XLM"
  confirm_mainnet
else
  if ! stellar keys address "$SOURCE" >/dev/null 2>&1; then
    step "creating the identity $SOURCE"
    stellar keys generate "$SOURCE" >&2
  fi
  OWNER="$(stellar keys address "$SOURCE")"
  step "funding $OWNER"
  stellar keys fund "$SOURCE" "${NET[@]}" >&2
fi

# ---- Helpers ------------------------------------------------------------------

# Simulation can come out slightly under what a transaction uses, which then
# fails with "operation instructions exceeds amount specified". This is the margin.
LEEWAY=5000000

# deploy CONTRACT [constructor arguments]: prints the new contract's address.
deploy() {
  local name="$1"
  shift
  step "deploying $name"
  stellar contract deploy --wasm "$(wasm "$name")" \
    --instruction-leeway "$LEEWAY" \
    --source-account "$SOURCE" "${NET[@]}" -- "$@"
}

# call ADDRESS FUNCTION [arguments]: sends a transaction. An optional argument
# (`Option<Address>`) has to be a JSON string, quotes included.
call() {
  local id="$1"
  shift
  step "calling $1"
  stellar contract invoke --id "$id" --source-account "$SOURCE" \
    --instruction-leeway "$LEEWAY" "${NET[@]}" --send=yes -- "$@" >/dev/null
}

# expect VALUE ADDRESS FUNCTION [arguments]: reads, and stops on another value.
expect() {
  local want="$1" id="$2" got
  shift 2
  got="$(stellar contract invoke --id "$id" --source-account "$SOURCE" \
    "${NET[@]}" --send=no -- "$@" | jq -r .)"
  [[ "$got" == "$want" ]] || fail "$1 returned '$got', expected '$want'"
  echo "ok    $1 = $got" >&2
}

RECORD="$(jq -n --arg network "$NETWORK" --arg variant "$VARIANT" --arg owner "$OWNER" \
  '{network: $network, variant: $variant, owner: $owner, contracts: {}}')"
record() { RECORD="$(jq --arg k "$1" --arg v "$2" '.contracts[$k] = $v' <<<"$RECORD")"; }

# A failure half-way leaves contracts on the ledger: say which.
finished=0
on_exit() {
  (( finished )) && return
  echo "Stopped before the end. Deployed so far:" >&2
  echo "$RECORD" >&2
}
trap on_exit EXIT

# ---- The token ----------------------------------------------------------------

TOKEN="$(deploy "cmtat-token-$VARIANT" \
  --owner "$OWNER" \
  --attributes "$(jq -c .attributes "$CONFIG")" \
  --config "$(jq -c .config "$CONFIG")")"
record token "$TOKEN"

# ---- Transfer rules -------------------------------------------------------------

if (( ${#RULES[@]} )); then
  ENGINE="$(deploy rule-engine --owner "$OWNER")"
  record rule-engine "$ENGINE"
  call "$ENGINE" bind_token --caller "$OWNER" --token "$TOKEN"
  call "$TOKEN" set_rule_engine --caller "$OWNER" --engine "\"$ENGINE\""

  for rule in "${RULES[@]}"; do
    RULE="$(deploy "$rule" --owner "$OWNER")"
    record "$rule" "$RULE"
    # Before add_rule: a registered rule with no executor stops every transfer.
    call "$RULE" bind_executor --caller "$OWNER" --executor "$ENGINE"
    # Without add_rule, the rule is deployed but never applied.
    call "$ENGINE" add_rule --caller "$OWNER" --rule "$RULE"
    expect "$ENGINE" "$RULE" executor
  done

  expect true "$ENGINE" is_token_bound --token "$TOKEN"
  expect "$ENGINE" "$TOKEN" rule_engine
  expect "${#RULES[@]}" "$ENGINE" rules_count
fi

# ---- Documents --------------------------------------------------------------------

if wants document-registry; then
  REGISTRY="$(deploy document-registry --owner "$OWNER")"
  record document-registry "$REGISTRY"
  call "$TOKEN" set_document_registry --caller "$OWNER" --registry "\"$REGISTRY\""
  expect "$REGISTRY" "$TOKEN" document_registry
fi

# ---- Snapshots and distributions ----------------------------------------------------

if wants snapshot-engine; then
  SNAPSHOTS="$(deploy snapshot-engine --owner "$OWNER" --token "$TOKEN")"
  record snapshot-engine "$SNAPSHOTS"
  # Without this call the token works, but no snapshot is ever recorded.
  call "$TOKEN" set_snapshot_engine --caller "$OWNER" --engine "\"$SNAPSHOTS\""
  expect "$SNAPSHOTS" "$TOKEN" snapshot_engine
fi

if wants distribution-vault; then
  VAULT="$(deploy distribution-vault --owner "$OWNER" --snapshot_engine "$SNAPSHOTS")"
  record distribution-vault "$VAULT"
  expect "$SNAPSHOTS" "$VAULT" snapshot_engine
fi

finished=1
step "done"
echo "$RECORD"
