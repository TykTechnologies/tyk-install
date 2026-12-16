# Tyk on bare metal / VMs

Tyk installed from rpm/deb packages with systemd. No container runtime.

## When to use this

Choose bare metal when a container runtime is genuinely unavailable — a locked-down or regulated
host, an existing VM fleet with established configuration management, or a policy that forbids
containers. Otherwise [`../docker/`](../docker/) or [`../kubernetes/`](../kubernetes/) will be less
work to run and upgrade.

| | Bare metal | Docker | Kubernetes |
| --- | --- | --- | --- |
| Redis / PostgreSQL | you provide | included | you provide |
| Upgrades | package manager, per host | change a tag | `helm upgrade` |
| Scaling out | provision another host | `--scale` | `replicaCount` |
| Config reload | `systemctl restart` | `compose restart` | rolling update |

## Configuration format

Tyk's native config files are JSON — `/opt/tyk-gateway/tyk.conf`,
`/opt/tyk-dashboard/tyk_analytics.conf`, `/opt/tyk-pump/pump.conf` — and JSON cannot carry
comments.

This path therefore configures Tyk through the environment instead. Every Tyk setting has a
`TYK_*` variable equivalent, so `confs/gateway.env` holds the same settings as
[`../docker/self-managed/confs/tyk.env`](../docker/self-managed/confs/tyk.env), with the same
`# PROD:`, `# PROD/PERFORMANCE:`, and `# SECURITY:` marker comments — so `profiles.py` works here
exactly as it does everywhere else:

```bash
python3 ../tools/profiles.py \
  audit confs/gateway.env --profile prod --profile security
```

Environment variables take precedence over the JSON file, so the packaged `tyk.conf` can be left
alone. The packaged units already read `/etc/default/tyk-<component>`, so that is where
`install.sh` writes — no systemd drop-in is needed for configuration.

**One catch, and it is the reason `install.sh` transforms the file rather than copying it.**
systemd's `EnvironmentFile` does *not* strip trailing comments: it takes everything after `=`
literally. So a line that works fine in Docker Compose —

```bash
TYK_GW_HTTPSERVEROPTIONS_USESSL=false # PROD: Set to true to enable SSL/TLS
```

reaches Tyk as the string `false # PROD: Set to true to enable SSL/TLS`, and the gateway exits with
`strconv.ParseBool: invalid syntax`. Docker Compose's `env_file` parser strips the comment; systemd
does not.

`install.sh` therefore installs a **sanitised copy** with comments removed, leaving the annotated
file in `confs/` as the human- and `profiles.py`-readable source. `verify.sh` fails if an installed
file still contains inline comments. Never copy `confs/*.env` to `/etc/default/` by hand.

## Prerequisites

| | |
| --- | --- |
| OS | RHEL / Rocky / Alma 8+, or Ubuntu / Debian. systemd required. |
| Redis | required by the Gateway and MDCB. Not installed by these scripts. |
| PostgreSQL | required by the Dashboard, Pump, MDCB, Developer Portal and AI Studio. Not installed by these scripts. |
| Licences | `TYK_LICENSE_KEY` (Dashboard), `TYK_MDCB_LICENSE` (MDCB), `TYK_PORTAL_LICENSE` (Developer Portal), `TYK_AI_LICENSE` (AI Studio Enterprise and its Edge Gateway, a licence issued for AI Studio 2.3). The Gateway, Pump, Tyk Sync and AI Studio Community, with its Edge Gateway, need none. |

Packages come from Tyk's own repositories on [packagecloud.io](https://packagecloud.io/tyk), one
per component:

| `--components` | Repository | Package | Service | Config (`confs/`) | Port |
| --- | --- | --- | --- | --- | --- |
| `gateway` | `tyk/tyk-gateway` | `tyk-gateway` | `tyk-gateway` | `gateway.env` | 8080 |
| `dashboard` | `tyk/tyk-dashboard` | `tyk-dashboard` | `tyk-dashboard` | `dashboard.env` | 3000 |
| `pump` | `tyk/tyk-pump` | `tyk-pump` | `tyk-pump` | `pump.env` | - |
| `mdcb` | `tyk/tyk-mdcb-stable` | `tyk-sink` | `tyk-sink` | `mdcb.env` | 9091 (RPC), 8181 (`/health`) |
| `portal` | `tyk/portal` | `portal` | `portal` | `portal.env` | 3001 |
| `sync` | `tyk/tyk-sync` | `tyk-sync` | none: a command-line tool in `/opt/tyk-sync` | - | - |
| `ai-studio` | `tyk/tyk-ai-studio` | `tyk-ai-studio` | `tyk-ai-studio` | `ai-studio.env` | 4000 (UI and API), 9090 (AI Gateway), 50051 (Edge Gateway gRPC) |
| `ai-studio-ee` | `tyk/tyk-ee-unstable` | `tyk-ai-studio-ee` | `tyk-ai-studio` | `ai-studio.env` | as `ai-studio` |
| `edge-gateway` | `tyk/tyk-ai-microgateway` | `tyk-microgateway` | `tyk-microgateway` | `edge-gateway.env` | 9091 |
| `edge-gateway-ee` | `tyk/tyk-ee-unstable` | `tyk-microgateway-ee` | `tyk-microgateway` | `edge-gateway.env` | 9091 |

Each config is written to `/etc/default/<service>`, which the packaged unit reads. The ports in the
table are the ones the `confs/` files set, chosen so every component can share one host.

- **MDCB** here is the control-plane side: install it with the Dashboard, Gateway and Pump. A
  data-plane Gateway on bare metal needs the `TYK_GW_SLAVEOPTIONS_*` settings from
  [`../docker/mdcb/data-plane/confs/tyk.env`](../docker/mdcb/data-plane/confs/tyk.env) in place of
  the Dashboard ones in `confs/gateway.env`.
- **Single sign-on** uses the Identity Broker built into the Dashboard and the Developer Portal
  (`TYK_DB_TIB_ENABLED` and `PORTAL_TIB_ENABLED` in their configs), so it has no package of its own
  here ([Tyk Identity Broker](https://tyk.io/docs/tyk-identity-broker/)).
- **AI Studio** installs as `ai-studio` (Community) or `ai-studio-ee` (Enterprise), and its Edge
  Gateway as `edge-gateway` or `edge-gateway-ee`, never both editions on one host: the Community
  and Enterprise packages install the same files and service. The Enterprise packages come from
  Tyk's repository named `tyk-ee-unstable`; the AI Studio 2.3 releases are published there.
  `confs/edge-gateway.env` points at an AI Studio on the same host; on another host set
  `CONTROL_ENDPOINT` to AI Studio's gRPC address and give each Edge Gateway its own `EDGE_ID`.
  Started together, the Edge Gateway's first attempt can fail because AI Studio is not up yet;
  systemd restarts it after five seconds and it connects then.
- **AI Studio's ports** differ from the package defaults (8080 for both AI Studio and the Edge
  Gateway), which clash with the Gateway. Usage telemetry is off, as it is by default from 2.3
  ([Telemetry](https://tyk.io/docs/ai-management/ai-studio/telemetry)).

Licences, which the configs read as `${VAR}`, come from `--env-file`. `install.sh` stops if one is missing.
So does the Gateway API secret, `TYK_GW_SECRET`, which the gateway and dashboard both read. Generate
it into the env file once, and use the same file on every host of one deployment:

```bash
sudo ../tools/set-gateway-secret.sh /root/tyk-licences.env   # keeps an existing secret
```

AI Studio also reads its secrets from there: `TYK_AI_SECRET_KEY` (`openssl rand -hex 32`; never
change it after the first start), `MICROGATEWAY_ENCRYPTION_KEY` (`openssl rand -hex 16`, exactly 32
characters), `CSRF_KEY` (`openssl rand -hex 32`) and `GRPC_AUTH_TOKEN` (`openssl rand -hex 16`),
and the Edge Gateway reuses the last two. Create its database first, for example
`CREATE DATABASE tyk_ai_studio OWNER tykuser;`.

## Install

Review the plan first. `--dry-run` changes nothing and works on any host, including macOS:

```bash
./install.sh --dry-run --components gateway,dashboard,pump
```

Then, on the Linux host:

```bash
sudo ./install.sh --components gateway,dashboard,pump --env-file /root/tyk-licences.env
```

The other components install the same way, alone or together:

```bash
sudo ./install.sh --components gateway,dashboard,pump,mdcb --env-file /root/tyk-licences.env
sudo ./install.sh --components portal --env-file /root/tyk-licences.env
sudo ./install.sh --components sync
sudo ./install.sh --components ai-studio,edge-gateway --env-file /root/tyk-ai.env        # Community
sudo ./install.sh --components ai-studio-ee,edge-gateway-ee --env-file /root/tyk-ai.env  # Enterprise
```

`--version` applies to every component in one run, and components have their own version numbers
(Pump, MDCB, Portal, Sync and AI Studio do not follow the Gateway), so pin one component per run.

To pin a version rather than taking the repository's latest:

```bash
sudo ./install.sh --components gateway --version 5.16.3
```

If your distribution is newer than Tyk's published builds, pin the upstream repository codename.
packagecloud 404s on an unknown codename and apt then reports "does not have a Release file":

```bash
# e.g. on Ubuntu 26.04 (resolute), for which no build is published
sudo ./install.sh --components gateway --os ubuntu --dist noble
```

Known-good: `ubuntu noble`/`jammy`, `debian bookworm`, `el 8`/`9`.

**A gateway installed without the dashboard** is switched automatically to file-based APIs
(`TYK_GW_USEDBAPPCONFIGS=false`, definitions from `/opt/tyk-gateway/apps`). Without that it would
point at a Dashboard that does not exist, and `/hello` would report `warn` with dashboard `fail`
while no APIs ever load.

Supply licences without putting them on a command line or in a tracked file:

```bash
sudo ./install.sh --components gateway,dashboard --env-file /root/tyk-licences.env
```

`install.sh` is idempotent: an already-installed package is skipped, and the config and drop-ins
are rewritten to the same content. It never prints a licence value.

What it does, in order: writes each component's packagecloud repository, pinned to its signing
key (no downloaded script is run), installs the packages, writes a comment-stripped copy of
`confs/<component>.env` to `/etc/default/tyk-<component>` (mode 0640), writes a hardening drop-in
per unit, then enables and restarts each service.

Signatures are always checked. On apt hosts the repository's signed `InRelease` file is verified
against the packagecloud key in `/etc/apt/keyrings/`. On dnf and yum hosts every package is
verified against Tyk's RPM signing key, which is imported into rpm first, and packagecloud's
metadata against the repository key.

### Air-gapped hosts

`--mirror` points the installer at an internal copy of the repositories, served over `https://`
or as a local directory (`file://`). It expects packagecloud's layout under one root
([Tyk's air-gapped guide](https://tyk.io/docs/api-management/air-gapped-deployment) describes
building the mirror):

```text
<root>/tyk.io.rpm.signing.key.2020           # RPM hosts: Tyk's package signing key
<root>/tyk-gateway/gpgkey                    # the repository key
<root>/tyk-gateway/debian/dists/bookworm/... # apt: as published, with the signed InRelease
<root>/tyk-gateway/el/9/x86_64/repodata/...  # dnf: packages plus createrepo metadata
```

Build it on a connected machine. For dnf, `reposync` and `createrepo_c` (per component). The
air-gapped host checks every package's signature at install time:

```bash
M=/srv/tyk-mirror; R=tyk-gateway
cat > /etc/yum.repos.d/tyk-sync.repo <<EOF
[tyk-sync]
name=tyk-sync
baseurl=https://packagecloud.io/tyk/$R/el/9/x86_64
repo_gpgcheck=0
gpgcheck=0
EOF
dnf reposync --repoid tyk-sync --newest-only --norepopath -p "$M/$R/el/9/x86_64"
createrepo_c "$M/$R/el/9/x86_64"
curl -fsSL -o "$M/$R/gpgkey" "https://packagecloud.io/tyk/$R/gpgkey"
curl -fsSL -o "$M/tyk.io.rpm.signing.key.2020" https://keyserver.tyk.io/tyk.io.rpm.signing.key.2020
```

For apt, copy the published files unchanged, so the signed `InRelease` still verifies: the
`dists/<codename>/` index files and the `.deb` files listed in them (a tool such as `debmirror`
does this). Copy the version you install and pin it with `--version`.

Then, on the air-gapped host:

```bash
sudo ./install.sh --components gateway --mirror file:///srv/tyk-mirror --version 5.16.3
```

`createrepo_c` writes new, unsigned metadata, so with `--mirror` dnf checks package signatures
only. Keys are only ever read over `https://` or from a local file.

## Configure

Edit the annotated source and re-run the installer, so the sanitising step is never skipped:

```bash
vi confs/gateway.env                 # the annotated source
sudo ./install.sh --components gateway   # re-renders /etc/default/tyk-gateway
```

Or edit the installed file directly — but with no inline comments:

```bash
sudo vi /etc/default/tyk-gateway
sudo systemctl restart tyk-gateway
```

Point the Gateway at your Redis and the Dashboard at your PostgreSQL — the defaults assume both on
`127.0.0.1`:

```bash
TYK_GW_STORAGE_ADDRS=127.0.0.1:6379
TYK_DB_STORAGE_MAIN_CONNECTIONSTRING=host=127.0.0.1 port=5432 user=tykuser password=... dbname=tyk_analytics
```

`systemd/` holds reference copies of the hardening drop-ins.
Review those against your environment before enabling them: `ProtectHome` and a read-only
filesystem will break custom plugin paths or certificates stored outside `/opt/tyk-gateway`.

## Bootstrap

A fresh Dashboard has no organisation or user. See
[`../docs/bootstrap.md`](../docs/bootstrap.md);
the admin API calls there apply unchanged, with `TYK_DB_ADMINSECRET` from
`/etc/default/tyk-dashboard`.

## Verify

```bash
./verify.sh --components gateway,dashboard,pump
./verify.sh --components gateway --route /your-listen-path/
./verify.sh --components mdcb,portal,sync
```

Checks unit state, whether each unit is enabled at boot, that config exists at
`/etc/default/<service>` and contains no inline comments, that the Gateway's and Dashboard's
`/hello` report `status=pass` rather than merely returning 200, MDCB `/health` and Portal `/ready`,
and Redis and PostgreSQL reachability. Exits non-zero on failure.

Pass `--route` to prove a request actually reaches an upstream. Units being active is not evidence
that traffic flows.

## Upgrade

Control plane before data planes, and never split Gateway and Dashboard minor versions.

```bash
sudo apt-get update && sudo apt-get install --only-upgrade tyk-gateway
# or
sudo yum update tyk-gateway

sudo systemctl restart tyk-gateway
./verify.sh --components gateway --route /your-listen-path/
```

Check the release notes first: <https://tyk.io/docs/developer-support/release-notes/overview>

## Uninstall

```bash
# Name the services and packages you installed (see the table under Prerequisites)
sudo systemctl disable --now tyk-gateway tyk-dashboard tyk-pump
sudo apt-get remove tyk-gateway tyk-dashboard tyk-pump    # or: yum remove
sudo rm -f /etc/default/tyk-gateway /etc/default/tyk-dashboard /etc/default/tyk-pump
sudo rm -rf /etc/systemd/system/tyk-*.service.d /etc/systemd/system/portal.service.d
sudo systemctl daemon-reload
```

## Troubleshooting

| Symptom | Check |
| --- | --- |
| unit `active` but `/hello` fails | `journalctl -u tyk-gateway -n 50`. Usually Redis. |
| unit fails immediately with `strconv.ParseBool` or similar | An inline comment reached the value. `grep ' # ' /etc/default/tyk-gateway` — re-run `install.sh` rather than hand-copying `confs/*.env`. |
| unit fails immediately | A malformed line in `/etc/default/tyk-*` — a stray quote is enough. |
| `/hello` returns 200 but `status=warn` | A component is failing. Usually a gateway pointed at a Dashboard that is not installed; see the note under Install. |
| `license is invalid` | `TYK_LICENSE_KEY` in `/etc/default/tyk-dashboard`. Trials expire. |
| apt: `does not have a Release file` | No published build for your codename. Pin with `--os`/`--dist`. |
| permission denied on start | SELinux. Check `ausearch -m avc -ts recent`. |

More in
[`../docs/debugging.md`](../docs/debugging.md).

## Before production

```bash
python3 ../tools/profiles.py \
  audit confs/*.env --profile prod --profile performance --profile security
```

Beyond the markers: `TYK_GW_NODESECRET` is inherited from the Docker configs as a hardcoded
development value and must be replaced (`openssl rand -hex 32`), the
PostgreSQL connection string carries a committed development password, and a single Redis or
PostgreSQL host is a data-loss risk rather than a tuning gap.

## Supported hosts

Supported on systemd hosts with the packages for `ubuntu noble`/`jammy`, `debian bookworm` and
`el 8`/`9`. A newer release of the same distribution works by pinning one of those codenames with
`--os`/`--dist`, as above. A healthy gateway install has the unit active and enabled, the config
installed with comments stripped, and `/hello` reporting `status=pass`.

## Reference

- <https://tyk.io/docs/tyk-self-managed/install/linux>
- <https://packagecloud.io/tyk>
- <https://tyk.io/docs/tyk-configuration-reference>
- <https://tyk.io/docs/planning-for-production>
