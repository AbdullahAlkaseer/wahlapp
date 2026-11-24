# Local Belenios spike

Synthetic data only. This uses the upstream **debug demo**, including fake
authentication and a mailbox readable at `/static/mail.txt`. It is bound to
`127.0.0.1:8001`; do not expose it publicly or enter real personal information.
There is no Flutter integration and no anonymity claim at this stage.

Verified locally on 2026-11-12: image built successfully, Compose configuration
validated, HTTP endpoint returned 200 with Belenios content, and `smoke.sh`
passed all five ballot validity checks, election verification, and exact tally
comparison. Threshold and privacy acceptance checks below have not run.
The upstream frontend dependency installation reported one moderate npm audit
finding; this baseline has not been cleared for production deployment.

Pinned source: https://github.com/glondu/belenios.git tag `3.1`, commit
`817c9678ef33468e05712740f703df065e6b1d02`. This is a baseline for compatibility
testing, not a production security endorsement. Inspect subsequent fixes before
selecting a deployment version. Source is AGPL-3.0; see upstream COPYING.

From the repository root, with Docker Desktop running in Linux container mode:

```powershell
git -c core.autocrlf=false clone --depth 1 --branch 3.1 https://github.com/glondu/belenios.git .local/belenios-src
git -C .local/belenios-src rev-parse HEAD
./tools/belenios/normalize-source.ps1
docker build -f .local/belenios-src/contrib/docker/demo.Dockerfile -t wahl-belenios:3.1-local .local/belenios-src
docker compose -f tools/belenios/compose.yaml up -d
docker compose -f tools/belenios/compose.yaml exec -T demo bash /spike/smoke.sh
```

Skip cloning if the checkout already exists; verify the commit instead. On
Windows the upstream shell scripts must retain LF line endings. For a clean
dedicated source checkout previously created with CRLF conversion, the included
`normalize-source.ps1` converts tracked shell scripts to LF without deleting files.
The
initial image download is approximately 2 GB, and compilation takes additional
time. The upstream base tag currently resolves to
`sha256:1eba65ddc6bc5873df10eaa6743143ee9d4d81c5bedfb016119528bc64874378`.

Open http://127.0.0.1:8001. Demo administrator login: choose `demo`, then `admin`.
The smoke test runs a separate CLI election with two contests, five fictional
voters, and three required trustee keys. It checks proofs and exact totals:
candidate counts `[3,2]`, party counts `[2,2,1]`. It is not a 3-of-5 threshold
test. All test keys live together inside the disposable container, so this does
not demonstrate independent trustees or separation of voter identity.

Runtime election data is stored in the container, not in the mounted source
directory. Stopping retains it; removing/recreating the container loses it.
Downloaded sources stay in ignored `.local/` and are not application assets.

```powershell
docker compose -f tools/belenios/compose.yaml stop
```

Next acceptance checks: threshold ceremony, insufficient-share refusal, invalid
ballots, wrong-election credentials, duplicate/revote semantics, independent
verification, and identity/credential/log linkage analysis. A single synthetic
constituency does not establish compatibility for all real ballot styles.

Upstream instructions: https://github.com/glondu/belenios/blob/3.1/INSTALL.md
