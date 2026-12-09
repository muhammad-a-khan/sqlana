# SQLANA
[![Solana crate](https://img.shields.io/crates/v/solana-core.svg)](https://crates.io/crates/solana-core)
[![codecov](https://codecov.io/gh/solana-labs/solana/branch/master/graph/badge.svg)](https://codecov.io/gh/solana-labs/solana)





A post quantum failover network for Solana.


SQLANA is an independent, open source fork of the Agave validator client. It keeps a
verified replica of Solana ledger and account state and it can take over transaction
processing if classical elliptic curve cryptography stops being trustworthy. It is a
fallback, not a replacement. Mainnet keeps running exactly as it does today and SQLANA
stays dormant behind it.

| | |
| --- | --- |
| status | pre release, not deployed |
| base | Agave validator, pinned to the mainnet feature set |
| cryptography | ML KEM 768, ML DSA 65, SLH DSA SHA2 128s |
| scope | ledger and account state, transaction path, account migration |
| activation | coordinated, never unilateral |

## Why this exists

Key material on every chain today rests on ECDSA over secp256k1 and on X25519 for key
exchange. Both fall to Shor given a large enough machine, and the exposure starts before
that machine exists because traffic captured now can be decrypted later.

Grover only halves symmetric margins, so SHA256 at 128 bit effective and ChaCha20 stay
usable. The asymmetric half is what breaks, and it breaks in the parts that decide who
owns an account: signatures, key agreement, validator identity, gossip handshake.

The migration window is the hard part. A chain cannot swap signature schemes in one
epoch. Accounts must be rekeyed while the old scheme still verifies, and the old scheme
must stop verifying before it becomes forgeable. SQLANA exists to hold that window open
with a network that already speaks the new scheme.

## Scope

In scope:

- post quantum signatures and key encapsulation at every protocol boundary
- continuous replication of verified ledger and account checkpoints
- a failover state machine with an explicit activation quorum
- account migration that preserves balances, token accounts, program derived addresses
  and ownership
- SVM compatibility, unchanged program ABI

Out of scope:

- competing with mainnet on throughput or fee market
- new program semantics
- bridges to other chains
- a token

## Architecture

```mermaid
flowchart LR
  subgraph M["mainnet, classical crypto"]
    L["leader, slot N"]
    V["vote tower"]
  end
  subgraph S["SQLANA replica set, post quantum"]
    R["replicator, verify"]
    C[("checkpoint store")]
    SH["shadow VM, replay"]
    A{"failover arbiter"}
    G["PQ gateway, ML DSA ingress"]
  end
  L -->|"checkpoint feed"| R
  V -->|"state digest"| SH
  R --> C
  C --> SH
  SH --> A
  A --> G
  G -.->|"activation certificate"| M
```

Replication runs continuously. The shadow VM replays every slot against the replicated
state so the replica set never lags behind a checkpoint by more than the digest window.
The arbiter is the only component allowed to move the network out of dormant.

## Cryptographic suite

Chosen from the NIST final set, no experimental primitives.

```mermaid
xychart-beta
  title "Payload size in bytes, lower is cheaper"
  x-axis ["MLDSA65 sig", "MLDSA87 sig", "SLHDSA sig", "MLKEM768 ct", "SHA256"]
  y-axis "bytes" 0 --> 8000
  bar [3309, 4627, 7856, 1088, 32]
```

| purpose | primitive | public key | signature or ciphertext |
| --- | --- | --- | --- |
| transaction signature | ML DSA 65 | 1952 B | 3309 B |
| validator identity | ML DSA 87 | 2592 B | 4627 B |
| account rekey proof | SLH DSA SHA2 128s | 32 B | 7856 B |
| gossip key agreement | ML KEM 768 | 1184 B | 1088 B |
| state digest | SHA256 | | 32 B |

Sizes drive the envelope. A 3309 byte signature does not fit the 1232 byte legacy
packet, so PQ transactions travel in the wide versioned envelope over QUIC. Signature
aggregation is not available for ML DSA, which means a 64 signature block carries about
212 KB of signatures alone.

## Checkpoints

A checkpoint is a signed summary of ledger state at a slot. Replicas accept a checkpoint
only when the digest chain matches and the signer set reaches the epoch threshold.

| field | type | meaning |
| --- | --- | --- |
| slot | u64 | checkpoint height |
| parent digest | [u8; 32] | previous checkpoint |
| state digest | [u8; 32] | account and ledger root |
| signer bitmap | [u8; 64] | which threshold members signed |
| aggregate | [u8; 4627] | validator identity signature |
| epoch | u64 | signing set epoch |

Checkpoints are pruned after the digest window. A replica that falls behind the window
resyncs from a snapshot instead of replaying.

## Failover states

```mermaid
stateDiagram-v2
  [*] --> DORMANT
  DORMANT --> SHADOW: replicas replay
  SHADOW --> ARMED: digest window stable
  ARMED --> ACTIVE: signed activation certificate
  ACTIVE --> RECONCILING: mainnet resumes
  RECONCILING --> DORMANT: state converged
  SHADOW --> DORMANT: quorum loss
  ARMED --> DORMANT: quorum loss
  ACTIVE --> DORMANT: quorum loss
```

Any state can drop back to DORMANT on a quorum loss. Activation requires a certificate
signed by the threshold, so a single operator cannot switch the network.

## Migration

Migration is per account and does not touch program logic.

1. account owner submits a rekey proof signed with the current key
2. the proof carries the new ML DSA public key and an SLH DSA commitment
3. the runtime stores both keys and marks the account as dual scheme
4. after the cutover epoch only the PQ key verifies

Program derived addresses are preserved because the derivation seed is unchanged. Token
accounts migrate with their mint and owner intact.

## Threat model

| adversary | capability | mitigation |
| --- | --- | --- |
| quantum, future | forge ECDSA given public key | PQ signatures from the cutover epoch on |
| quantum, passive | record traffic, decrypt later | ML KEM 768 on every handshake |
| single operator | activate early | signed activation certificate, threshold |
| replica set split | divergent checkpoints | digest chain, highest slot wins on heal |
| replayed checkpoint | old checkpoint resubmitted | parent digest must match the head |

## Compatibility

| surface | state |
| --- | --- |
| program ABI | unchanged |
| transaction format | wide envelope, legacy still accepted pre cutover |
| RPC | same methods, PQ fields added |
| CLI | same commands, rekey subcommand added |
| account layout | dual scheme field appended, offsets stable |

## Roadmap

```mermaid
gantt
  title Delivery plan
  dateFormat YYYY-MM-DD
  axisFormat %Y-%m
  section Fork
  PQ signature path behind a flag :a1, 2027-01-04, 88d
  section Replication
  checkpoint feed, shadow replay :a2, 2027-04-05, 88d
  section Accounts
  rekey proofs, dual scheme :a3, 2027-07-05, 88d
  section Failover
  arbiter, activation certificate :a4, 2027-10-04, 88d
  section Rehearsal
  cutover epoch drill :a5, 2028-01-03, 88d
```

## Open problems

- ML DSA signatures are large, a 64 signature block is 212 KB before payload
- no aggregation primitive, so vote transactions cost more than today
- SLH DSA verification is slow enough to matter in the rekey path
- checkpoint feed needs a source that survives a mainnet halt
- threshold signing set has to be geographically and organisationally split
- account migration needs a public registry so users can audit their own rekey

  ## Post quantum wallet

The initial wallet implementation establishes a post quantum account model on Solana, preceding native protocol level support for quantum resistant signatures.

Address: `2PYdgRLGPF5n6TdSmEHdWcFxUtVxTcF4v2JLA4pUYUa7`

## Repository layout

| path | contents |
| --- | --- |
| crates | validator fork, replication, arbiter, gateway |
| src | runtime and transaction path |
| docs | design notes, migration, threat model |
| scripts | local cluster bring up |
| benchmarks | replay and signature throughput |



## Contributing

Design notes live in docs. Open an issue before a pull request that touches the
transaction path or the checkpoint format, both are under change.
