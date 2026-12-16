# Runtime

Per-platform commands. Every path is relative to the repository root.

## Docker

```bash
cd docker/<target>
cp .env.example .env          # then fill in licence values; .env is gitignored
../../tools/set-gateway-secret.sh .env   # ../../../ from docker/mdcb/*; keeps an existing secret
docker compose up -d
docker compose ps
docker compose logs -f tyk-gateway
```

Startup ordering is encoded in the Compose files with healthchecks and
`depends_on: condition: service_healthy`, so `up -d` handles it. Redis and PostgreSQL become
healthy, then the Dashboard and Gateway start; the Gateway retries until the Dashboard answers.
The Tyk images have no shell, `curl` or `wget`, so the Tyk containers carry no healthcheck: probe
`/hello` (Gateway, Dashboard) and `/ready` (Portal) from the host, or run
`tools/verify_deployment.sh`.

```bash
docker compose restart tyk-gateway   # reload after editing confs/*.env or apps/
docker compose down                  # stop, keep volumes
docker compose down -v               # stop and DESTROY data - confirm first
```

The Gateway reads API definitions and policies at startup. In OSS, editing a file under
`docker/oss/apps/` requires `docker compose restart tyk-gateway`; the mount is read-only, so the
Gateway will not rewrite it.

**`docker/getting-started/` is the exception to all of the above.** It has no `.env.example`, and
its `docker-compose.yml` is a small override fragment — one `httpbin` service — not a standalone
stack. `docker compose up -d` there deploys no Tyk at all. Use its script, which layers the
fragment over the self-managed stack:

```bash
# The licence goes in ../self-managed/.env -- see below for why
cp ../self-managed/.env.example ../self-managed/.env   # then fill in the licence
cd docker/getting-started && ./start.sh
```

For reference, that runs:
`docker compose -p tyk-getting-started -f ../self-managed/docker-compose.yml -f docker-compose.yml up -d`

**The licence goes in `docker/self-managed/.env`, not in `getting-started/`.** Compose takes its
project directory from the *first* `-f` file, so it reads `docker/self-managed/.env`. A `.env`
placed in `getting-started/` is silently ignored: with one there, `compose config` still warns
`"TYK_LICENSE_KEY" variable is not set`; with one in `../self-managed/`, it does not.

Compose profiles gate optional components:

```bash
docker compose --profile analytics up -d   # adds Pump in docker/oss/
```

## Kubernetes (Helm)

```bash
helm repo add tyk-helm https://helm.tyk.io/public/helm/charts/
helm repo update

kubectl create namespace tyk
kubectl config current-context          # confirm the target BEFORE installing

# Redis and PostgreSQL are not part of the Tyk charts. The exact Bitnami
# commands and pinned chart versions are in each kubernetes/*/README.md.

helm upgrade --install tyk tyk-helm/<chart> --version <pinned chart version> -n tyk \
  -f kubernetes/<target>/values.yaml \
  -f <overlay>.yaml
```

`helm upgrade --install` is idempotent, which is what makes the idempotency check meaningful:
running it twice must report the same revision content.

```bash
kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=postgresql -n tyk --timeout=300s
kubectl get pods -n tyk
kubectl logs -n tyk deploy/gateway-tyk-tyk-gateway -f
kubectl port-forward -n tyk svc/gateway-svc-tyk-tyk-gateway 8080:8080
```

Charts by edition: `tyk-oss`, `tyk-stack`, `tyk-data-plane`, `tyk-control-plane`, `tyk-operator`.

## OpenShift

As Helm, plus the SCC overlay and Routes instead of Ingress. Self-Managed and hybrid ship the
overlay; pass it on the install and on every later upgrade:

```bash
helm upgrade --install tyk tyk-helm/tyk-stack -n tyk --version 5.5.0 \
  -f kubernetes/helm-self-managed/values.yaml \
  -f kubernetes/helm-self-managed/values-openshift.yaml

oc expose svc gateway-svc-tyk-tyk-gateway -n tyk --port=8080
oc get routes -n tyk
```

For `helm-oss` and `helm-mdcb`, generate the overlay first:

```bash
python3 tools/profiles.py \
  apply kubernetes/helm-oss/values.yaml --profile openshift -o openshift-values.yaml
```

On OpenShift Local (CRC), prefer `kubectl port-forward` over Routes to avoid DNS setup.

## Observability add-on

Self-Managed and hybrid can export traces, metrics and logs over OpenTelemetry to a bundled
collector, Prometheus, Tempo, Loki and Grafana. It is an overlay, so the base stack is unchanged:

```bash
# Docker: from docker/self-managed or docker/hybrid
docker compose -f docker-compose.yml -f docker-compose.otel.yml up -d

# Helm: add the values-otel.yaml overlay to the install command
helm upgrade --install tyk tyk-helm/tyk-stack -n tyk --version 5.5.0 \
  -f kubernetes/helm-self-managed/values.yaml -f kubernetes/helm-self-managed/values-otel.yaml
```

Read `docker/observability/README.md` or `kubernetes/observability/README.md` first; the
Kubernetes path installs the backends with its own charts and a post-renderer.

## MDCB ordering

The control plane must be serving RPC before any data plane starts, or the data plane's handshake
fails and it retries with backoff:

1. Control plane: Redis, PostgreSQL, Dashboard, MDCB.
2. Read the org ID, API key, and group ID from the control-plane Dashboard.
3. Data plane: its own local Redis, then the Gateway in RPC mode.

A data plane started early is not broken — it will connect once the control plane is up. Confirm
rather than assuming, with `check_rpc` in `tools/verify_deployment.sh`.

## Bare metal

```bash
sudo ./baremetal/install.sh --components gateway,dashboard,pump
# also: mdcb, portal, sync, ai-studio(-ee), edge-gateway(-ee) (baremetal/README.md lists each)
./baremetal/install.sh --dry-run --components gateway   # prints the plan, changes nothing
sudo systemctl status tyk-gateway
sudo journalctl -u tyk-gateway -f
./baremetal/verify.sh
```

Configuration is supplied as systemd `EnvironmentFile` drop-ins under `baremetal/confs/`, using
the same `TYK_GW_*` variables and the same marker comments as the Docker `confs/*.env`. Reload
after editing:

```bash
sudo systemctl daemon-reload && sudo systemctl restart tyk-gateway
```

## Upgrading

Always control plane before data planes, and never split Gateway and Dashboard minor versions.

```bash
# Docker: change the version in .env, then
docker compose pull && docker compose up -d

# Helm
helm upgrade tyk tyk-helm/<chart> -n tyk -f ... --version <chart-version>
```

Re-run `verify_deployment.sh` after any upgrade. An upgrade that leaves components healthy but
stops proxying is the failure mode worth catching.

### Gateway API secret

From 5.17, Tyk Gateway refuses to start when its secret (`TYK_GW_SECRET`, `secret` in `tyk.conf`)
is empty or `352d20ee67be67f6340b4c0605b044b7`, the value Tyk's example configurations and earlier
versions of this repository shipped. The configurations here no longer carry a value:
`tools/set-gateway-secret.sh` generates one into `.env` (`TYK_API_SECRET` on Helm, and the
`--env-file` on bare metal), and Compose, `install.sh` and the Helm steps stop until it is set.

A deployment created with that old value needs a new secret before it moves to 5.17. The Gateway
and the Dashboard encrypt stored certificates with this secret unless
`security.private_certificate_encoding_secret` is set, so change it in two steps, or the
certificates they hold can no longer be read:

1. Set `security.private_certificate_encoding_secret` to the old value on the Gateway, the
   Dashboard and MDCB, and restart them.

   ```bash
   TYK_GW_SECURITY_PRIVATECERTIFICATEENCODINGSECRET=352d20ee67be67f6340b4c0605b044b7   # Gateway
   TYK_DB_SECURITY_PRIVATECERTIFICATEENCODINGSECRET=352d20ee67be67f6340b4c0605b044b7   # Dashboard
   TYK_MDCB_SECURITY_PRIVATECERTIFICATEENCODINGSECRET=352d20ee67be67f6340b4c0605b044b7 # MDCB
   ```

2. Generate the new secret, which both the Gateway (`TYK_GW_SECRET`) and the Dashboard
   (`TYK_DB_TYKAPI_SECRET`) read, and restart them.

MCP OAuth broker grants and data plane RPC backups made with the old secret are not kept. See
[Change the API Secret Safely](https://tyk.io/docs/deployment/default-secrets-reference#change-the-api-secret-safely).
