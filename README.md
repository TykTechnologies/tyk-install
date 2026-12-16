<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/tyk-logo-light.svg">
    <img alt="Tyk" src=".github/assets/tyk-logo.svg" width="200">
  </picture>
</p>

# Tyk Install Repository

[![Licence: MPL-2.0](https://img.shields.io/badge/licence-MPL--2.0-8836FB)](LICENSE)
[![Lint](https://img.shields.io/github/actions/workflow/status/TykTechnologies/tyk-install/lint.yml?branch=main&label=lint&color=8836FB)](https://github.com/TykTechnologies/tyk-install/actions/workflows/lint.yml)
[![Agent skills: tyk-skills](https://img.shields.io/badge/agent_skills-tyk--skills-8836FB)](#deploy-with-an-ai-coding-agent)

Tyk deployment configurations for Docker, Kubernetes, and bare metal. All configurations are transparent, documented, follow best practices, and ready to use. An AI coding agent can [deploy and verify Tyk from it](#deploy-with-an-ai-coding-agent) with the Tyk agent skills.

## Prerequisites

**Open source vs paid** - Tyk Gateway and Tyk Pump are open source (MPL 2.0) and need no license. Tyk Dashboard, Tyk Developer Portal, Tyk Operator and Tyk Multi Data Center Bridge (MDCB) need a license key: request one with a [Tyk Self-Managed trial](https://tyk.io/self-managed-trial/) (the key arrives by email). For a hosted control plane, [create a Tyk Cloud account](https://tyk.io/docs/getting-started/create-account). The canonical comparison is [Tyk deployment options and licensing](https://tyk.io/docs/apim).

To run only the open source Gateway, use [`docker/oss/`](./docker/oss/) or [`kubernetes/helm-oss/`](./kubernetes/helm-oss/) here, or the two-minute [Tyk Open Source Gateway quick start](https://tyk.io/docs/deployment-and-operations/tyk-open-source-api-gateway/quick-start). The Docker OSS stack ships a keyed example API in the current Tyk OAS format and a [five-minute proof of concept](./docker/oss/#five-minute-proof-of-concept-one-keyed-api-10-requests-per-minute): one API key, 10 requests per minute, the 429 that proves it.

Required licenses depend on deployment type:

- **OSS**: none
- **Self-Managed**: Dashboard license, Portal license (optional); the Helm values also enable the Operator, which needs an Operator license (or set `global.components.operator=false`)
- **Hybrid**: Tyk Cloud account with MDCB credentials
- **MDCB**: Dashboard license and MDCB license
- **Operator**: Operator license
- **AI Studio**: none for Community Edition, AI license for Enterprise Edition

## Quick Start

### Open source Gateway, no licence

```bash
git clone https://github.com/TykTechnologies/tyk-install && cd tyk-install/docker/oss
cp .env.example .env && ../../tools/set-gateway-secret.sh .env && docker compose up -d
until curl -sf localhost:8080/hello >/dev/null; do sleep 2; done
curl -s localhost:8080/httpbin/get    # proxied through Tyk to a local upstream
../../tools/verify_deployment.sh --edition oss --route /httpbin/get
```

See the [OSS guide](./docker/oss/) for the keyed example and the rate-limit proof of concept.

### Self-Managed, with a licence

The fastest way to try Tyk Self-Managed is the Getting Started deployment. It starts the full stack and preloads sample APIs, policies and a configured Developer Portal:

```bash
git clone https://github.com/TykTechnologies/tyk-install
cd tyk-install/docker/self-managed
cp .env.example .env   # set TYK_LICENSE_KEY and TYK_PORTAL_LICENSE; start.sh generates TYK_GW_SECRET
cd ../getting-started
./start.sh
../../tools/verify_deployment.sh --edition self-managed
```

The sample APIs need an API key, so add `--route` with a key-free API of your own to prove a request reaches an upstream. Log in to Tyk Dashboard at `http://localhost:3000` with `developer@tyk.io` / `specialpassword`. For the full walkthrough, see the [getting-started guide](./docker/getting-started/) and the [Tyk Self-Managed quick start](https://tyk.io/docs/getting-started/quick-start).

Or choose a deployment:

### Docker

| Deployment       | Description                                                     | Guide                            |
| ---------------- | --------------------------------------------------------------- | -------------------------------- |
| **OSS**          | Open source Gateway and Redis. No license, no Dashboard. Keyless and keyed (Tyk OAS) examples, a 10 requests/minute key in five minutes | [README](./docker/oss/)          |
| **Getting Started** | Self-Managed stack with sample APIs, policies and Portal content (`start.sh`) | [README](./docker/getting-started/) |
| **Self-Managed** | Full stack: Dashboard, Gateway, Portal, Pump, Redis, PostgreSQL | [README](./docker/self-managed/) |
| **Hybrid**       | Data plane connecting to Tyk Cloud/MDCB: Gateway, Pump, Redis   | [README](./docker/hybrid/)       |
| **MDCB**         | Self-managed control plane plus remote data planes              | [README](./docker/mdcb/)         |
| **AI Studio**    | AI Studio, Edge Gateway, analytics pulse, and PostgreSQL        | [README](./docker/ai-studio/)    |

### Kubernetes (Helm)

| Deployment       | Description                             | Guide                                       |
| ---------------- | --------------------------------------- | ------------------------------------------- |
| **OSS**          | Open source Gateway using `tyk-oss` chart | [README](./kubernetes/helm-oss/)          |
| **Self-Managed** | Full stack using `tyk-stack` chart      | [README](./kubernetes/helm-self-managed/)   |
| **Hybrid**       | Data plane using `tyk-data-plane` chart | [README](./kubernetes/helm-hybrid/)         |
| **MDCB**         | `tyk-control-plane` and `tyk-data-plane` charts | [README](./kubernetes/helm-mdcb/)   |
| **AI Studio**    | AI Studio, Edge Gateway, PostgreSQL     | [README](./kubernetes/helm-ai-studio/)      |
| **Operator**     | Standalone Tyk Operator                 | [README](./kubernetes/standalone-operator/) |

Self-Managed and Hybrid both run on Red Hat OpenShift from tyk-charts 5.4.0 by layering their
`values-openshift.yaml` overlay. See each guide's "Deploying on Red Hat OpenShift" section.

### Bare metal / VMs

| Deployment  | Description                                                                                     | Guide                  |
| ----------- | ----------------------------------------------------------------------------------------------- | ---------------------- |
| **All packaged components** | rpm/deb packages with systemd, no containers: Gateway, Dashboard, Pump, MDCB, Developer Portal, Tyk Sync, AI Studio and its Edge Gateway | [README](./baremetal/) |

### Observability (Optional)

OpenTelemetry traces, metrics and logs for Self-Managed and Hybrid, with an OpenTelemetry Collector,
Prometheus, Alertmanager, Tempo, Loki and Grafana. Ten Grafana dashboards and 47 alert rules cover the
Gateway, Dashboard, MDCB and Developer Portal, and the collector can also send to another backend.

| Platform   | Description                                                                 | Guide                                     |
| ---------- | --------------------------------------------------------------------------- | ----------------------------------------- |
| **Docker** | `docker-compose.otel.yml` overlay for Self-Managed and Hybrid               | [README](./docker/observability/)         |
| **Kubernetes** | Helm values, `values-otel.yaml` overlays and a post-renderer            | [README](./kubernetes/observability/)     |
| **Shared** | Dashboards, alert rules, collector config and component settings            | [README](./observability/)                |

## Deploy with an AI coding agent

The `tyk-deployment` agent skill deploys Tyk from this repository. It is part of the
[tyk-skills](https://github.com/TykTechnologies/tyk-skills) plugin, together with the other Tyk
skills. Install it once:

```bash
# Claude Code
claude plugin marketplace add TykTechnologies/tyk-skills
claude plugin install tyk-skills@tyk-skills

# Codex CLI
codex plugin marketplace add TykTechnologies/tyk-skills
codex plugin add tyk-skills@tyk-skills

# Any other agent supported by the skills CLI
npx skills add TykTechnologies/tyk-skills
```

Then ask for what you need, for example "deploy Tyk OSS locally", "install the self-managed stack
on my cluster" or "is this values.yaml production ready?". The skill works on a clone of this
repository, in three phases:

| Phase | What it does |
| --- | --- |
| Plan | Picks a topology from the [topology matrix](./docs/topology-matrix.md), checks prerequisites, writes a deployment plan. Applies nothing. |
| Run | Deploys, bootstraps, and verifies with a request through the gateway rather than container status. Starts only once you have approved the plan. |
| Review | Audits a config against the production guidance in these files and can generate the OpenShift overlay. |

An agent working inside a clone also reads [AGENTS.md](AGENTS.md).

### Tools

The same tools work without an agent:

| Tool | What it does |
| --- | --- |
| [`tools/preflight.py`](./tools/preflight.py) | Checks a machine or cluster for what a deployment needs and prints the fix for each gap |
| [`tools/verify_deployment.sh`](./tools/verify_deployment.sh) | Proves a deployment works: health, licence, and a request through the gateway to an upstream |
| [`tools/profiles.py`](./tools/profiles.py) | Reads the production, performance, security and OpenShift guidance in the config files |
| [`tools/check_topology_matrix.py`](./tools/check_topology_matrix.py) | Checks that every path in the [topology matrix](./docs/topology-matrix.md) exists |

The production, performance, security and OpenShift guidance lives as marker comments beside the
settings it applies to (`# PROD:`, `# PROD/PERFORMANCE:`, `# SECURITY:`,
`# Required for deploying on RedHat OpenShift`), and `profiles.py` reads them so the advice cannot
drift from the configuration:

```bash
python3 tools/profiles.py \
  audit kubernetes/helm-self-managed/values.yaml --profile prod --profile security
```

[`docs/`](./docs/) has the topology matrix and the prerequisites, runtime, bootstrap and debugging
guides the skills and tools refer to. For hosts with no access to public registries, see
[air-gapped deployments](./docs/air-gapped.md).

## Utilities

### Bootstrap Utility

Automated setup for Tyk deployments - creates organization, admin user, test API, policies, and Portal configuration.

| Utility       | Description                                  | Guide                        |
| ------------- | -------------------------------------------- | ---------------------------- |
| **Bootstrap** | Automated org/admin/API/Portal bootstrapping | [README](./utils/bootstrap/) |

### Docker Utilities

Located in `docker/utils/`:

| File                    | Description                                                                       |
| ----------------------- | --------------------------------------------------------------------------------- |
| `dbs.sql`               | PostgreSQL initialization script (creates `tyk_dashboard` and `portal` databases) |
| `crt-generator.sh`      | TLS certificate generator for Gateway and Dashboard                               |
| `GeoLite2-Country.mmdb` | MaxMind GeoIP database for country-level IP analytics                             |

## Repository Structure

```text
tyk-install/
├── AGENTS.md              # The contract for AI coding agents working in this repository
├── docs/                  # Topology matrix; prerequisites, runtime, bootstrap, debugging, air-gapped
├── tools/                 # preflight, verify_deployment, profiles, topology matrix check
├── baremetal/             # rpm/deb packages plus systemd
├── docker/
│   ├── oss/               # Open source Gateway and Redis, no license
│   ├── self-managed/      # Full stack Docker deployment
│   ├── getting-started/   # Self-Managed plus sample APIs and Portal content (start.sh)
│   ├── hybrid/            # Hybrid data plane Docker deployment
│   ├── mdcb/              # Self-managed control plane and data plane
│   ├── ai-studio/         # AI Studio Docker deployment
│   ├── observability/     # Optional observability stack (docker-compose.otel.yml overlays)
│   └── utils/             # Shared Docker utilities
├── kubernetes/
│   ├── helm-oss/          # Open source Gateway Helm deployment
│   ├── helm-self-managed/ # Full stack Helm deployment
│   ├── helm-hybrid/       # Hybrid data plane Helm deployment
│   ├── helm-mdcb/         # Control plane and data plane Helm values
│   ├── helm-ai-studio/    # AI Studio Helm deployment
│   ├── observability/     # Optional observability stack (Helm values, post-renderer)
│   └── standalone-operator/ # Tyk Operator deployment
├── observability/         # Dashboards, alert rules and collector config for both platforms
└── utils/
    └── bootstrap/         # Bootstrap automation utility
```

## Resources

- [Tyk Self-Managed Trial](https://tyk.io/self-managed-trial/)
- [Tyk deployment options and licensing](https://tyk.io/docs/apim)
- [Tyk Documentation](https://tyk.io/docs/)
- [Tyk Helm Charts](https://github.com/TykTechnologies/tyk-charts)
- [Release Notes](https://tyk.io/docs/developer-support/release-notes/overview)
- [Support](https://support.tyk.io/hc/en-gb)

## License

This repository is licensed under the [Mozilla Public License 2.0](LICENSE). The licence covers the files in this repository; Tyk components that need a licence key still need one to run.
