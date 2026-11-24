#!/usr/bin/env bash
# Synthetic test only: all roles run on one machine, so this demonstrates
# cryptographic interoperability, not independent operation or voter anonymity.
set -euo pipefail
umask 077
tool() { /home/belenios/_run/usr/bin/belenios-tool "$@"; }
election_dir=$(mktemp -d /tmp/wahl-smoke.XXXXXXXX)
cd "$election_dir"
uuid=$(tool setup generate-token)
tool setup generate-credentials --uuid "$uuid" --group Ed25519 --count 5 > credential-generation.log
mv ./*.pubcreds public_creds.json
mv ./*.privcreds private_creds.json
for trustee in 1 2 3; do
  tool setup generate-trustee-key --group Ed25519 > "trustee-$trustee.log"
done
cat ./*.pubkey > public_keys.jsons
tool setup make-trustees
tool setup make-election --uuid "$uuid" --group Ed25519 --template /spike/questions.json
tool archive init
jq -r '.[]' private_creds.json > credentials.txt
cat > choices.jsonl <<'CHOICES'
[[1,0],[1,0,0]]
[[0,1],[0,1,0]]
[[1,0],[0,0,1]]
[[0,1],[1,0,0]]
[[1,0],[0,1,0]]
CHOICES
paste credentials.txt choices.jsonl > inputs.tsv
while IFS=$'\t' read -r credential choice; do
  printf '%s\n' "$credential" > current.credential
  printf '%s\n' "$choice" > current.choice
  tool election generate-ballot --privcred current.credential --choice current.choice > current.ballot
  tool election verify-ballot --ballot current.ballot
  tool archive add-event --type=Ballot < current.ballot
done < inputs.tsv
tool election verify
tool archive add-event --type=EndBallots < /dev/null
tool election compute-encrypted-tally | tool archive add-event --type=EncryptedTally
index=1
for key in ./*.privkey; do
  tool election decrypt --privkey "$key" --trustee-id "$index" | tool archive add-event --type=PartialDecryption
  index=$((index + 1))
done
tool election compute-result > result.json
jq -e '(.result | map(map(tonumber))) == [[3,2],[2,2,1]]' result.json > /dev/null
tool archive add-event --type=Result < result.json
tool election verify
printf 'PASS: five encrypted ballots; verified totals [[3,2],[2,2,1]].\n'
printf 'Synthetic artifacts remain inside this disposable container: %s\n' "$election_dir"
