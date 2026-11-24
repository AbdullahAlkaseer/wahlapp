# Verifiable voting integration assessment

Date: 2026-11-12. Status: design proposal; encryption is not implemented.

## Decision

Evaluate a separately deployed Belenios instance as the first integration
candidate for this remote voting app. Keep the existing Flutter app for election
information and eligibility workflows, and use the selected engine's voting
client and verifier rather than reimplementing its cryptography in Dart.
This is an integration recommendation, not a claim that Belenios is universally
stronger than Helios or that either engine provides anonymous network access.

Helios remains a comparator for a complete online voting workflow. ElectionGuard
is a candidate if a custom election infrastructure is justified: it supplies
cryptographic building blocks but does not replace registration, authorization,
anonymous credential issuance, or election operations.

Belenios published a branch-governance notice on 2026-11-04: its academic platform
uses the reviewed 3.1 line plus fixes, while subsequent master development is
under separate governance. Evaluate a pinned release and its security history;
do not choose an unpinned master build or assume certification.

## Findings in this repository

| Component | Current behavior | Required integration change |
| --- | --- | --- |
| `lib/screens/vote_screen.dart`, `validateCurrentVote` | Sends candidate and party IDs to `/validate-vote` | Validate public ballot structure locally; use engine proofs for submitted ballot validity |
| Same file, `submitCurrentVote` | Sends plaintext choices with a Firebase bearer token to `/vote` over a loopback HTTP URL | Use engine voting flow; never send choices to the identity backend; HTTPS in deployment |
| `backend/app.py`, `submit_vote` | Resolves UID and receives choices in one request | Retire this route for secure elections; retain a separate eligibility boundary |
| `backend/services/vote_submission_service.py` | Writes plaintext ballots and UID participation records in one Firestore transaction with timestamps | Do not use this storage path for secure elections; transaction metadata can link records |
| `backend/services/results_service.py` | Reads individual plaintext ballots and calculates live totals | Consume only closed, verified engine results with published verification artifacts |
| `firebase.json` | Contains Flutter configuration; no Firestore access rules configured here | Inspect deployed rules and IAM separately; local configuration does not establish database protection |

## Target boundaries

1. Freeze the election definition, constituency ballot styles, candidates,
   parties, selection limits, and public election key before voting opens.
   Bind all proofs, credentials and results to that definition.
2. Keep identity verification and constituency eligibility in an identity service.
   A typed address alone is not evidence of constituency eligibility.
3. Use the engine's supported credential lifecycle and an independently operated
   credential authority where available. Inspect precisely which authority can
   link identity, credential and ballot. Do not label ordinary JWTs or random
   bearer tokens as anonymous credentials.
4. Encrypt and construct ballot validity proofs in the voting client. An
   authenticated plaintext preflight request would defeat this boundary.
5. Accept ballots through the engine's credential verification and duplicate-vote
   policy. Publish encrypted ballots and a verifiable election record. Define
   whether revoting is allowed; preserve the engine's semantics rather than
   imposing the legacy `hasVoted` flag on it.
6. Use independently held trustee shares. A target of 3-of-5 is subject to
   confirmation against the chosen version and configuration. No shares belong
   in Flask, Firestore, application bundles, or a shared administrator account.
7. Freeze the ballot box before tallying. Verify proofs and election-record
   consistency before trustees release decryption shares. Publish aggregate
   results and proofs; provide an independent verifier and a voter tracker.

## Privacy claims and limits

- Vote secrecy depends on the protocol assumptions, trustee collusion threshold,
  correct client execution, and protection of private keys and randomness.
- Hiding the choice is distinct from hiding participation or preventing linkage
  between an identity and encrypted ballot. Inspect registration records,
  credential delivery, engine records, access logs, analytics, IP addresses,
  crash reporting and timestamps across all services.
- Separate operators and services reduce linkage opportunities; they do not
  alone prove unlinkability against colluding operators or a network observer.
  Strong identity unlinkability is an unresolved acceptance requirement until
  the selected credential protocol and deployment are reviewed.
- A compromised client can expose or change a choice before encryption. Public
  verification needs actual independent checks and a defined challenge/audit
  process; a receipt alone does not establish every security property.
- Remote voting does not automatically resist coercion or vote buying. Small
  constituency totals can disclose choices by inference. Define publication
  thresholds and avoid fine-grained live results.
- Existing plaintext ballots cannot retroactively gain secrecy. Start a new
  election namespace and document legacy retention; do not silently mix formats.

## Implementation and acceptance sequence

1. Pin and locally deploy an engine for a synthetic election. Confirm licensing,
   trustee setup, credential delivery, revoting policy, and supported integration
   interfaces from that exact release. No production accounts or ballots.
2. Exercise the two-contest constituency model with synthetic voters. Confirm
   that ballot styles cannot reveal identity in small groups. Determine whether
   the supported client can express the complete ballot without protocol changes.
3. Verify the exported election record independently. Reject modified ballots,
   invalid proofs, wrong-election credentials and unauthorized ballot styles;
   test replay, concurrent submissions, retry recovery and post-close submissions.
4. Run a trustee ceremony with independent participants; verify successful
   threshold tally and refusal below threshold. Check missing or invalid shares
   and malicious or inconsistent election records.
5. Inspect traffic and stored data for plaintext choices, UID-to-ballot mappings,
   token leakage and timing correlation. Record which operators can establish
   each linkage and under what collusion assumptions.
6. Integrate Flutter entry, tracker and results views only after this spike.
   Disable legacy validation/submission and live plaintext result paths for the
   new election. Require independent cryptographic and deployment review before
   making strong privacy claims or handling consequential elections.

No application behavior was changed by this assessment. Deployment compatibility,
API support and anonymity guarantees remain to be demonstrated in the spike.

## Primary sources

- Belenios features, release fixes and governance notice: https://www.belenios.org/
- Belenios independent verification instructions: https://www.belenios.org/instructions.html
- Helios secrecy, trustees and remote voting limitations: https://vote.heliosvoting.org/faq
- Helios participation metadata: https://vote.heliosvoting.org/privacy
- ElectionGuard specifications: https://electionguard.vote/spec/
