#!/usr/bin/env bash
# Give a .env file its own Gateway API secret (x-tyk-authorization).
#
#   tools/set-gateway-secret.sh <env-file> [VARIABLE]     VARIABLE defaults to TYK_GW_SECRET;
#                                                          the Helm paths use TYK_API_SECRET
#
# Writes a fresh `openssl rand -hex 32` value when the variable is missing, empty, or the
# value Tyk's example configurations used to publish. Any other value is kept, so running it
# again never changes a secret already in use. The value is never printed.
#
# From 5.17, Tyk Gateway refuses to start with an empty or published secret. Earlier releases
# accept either, which leaves the Gateway API open to anyone who can reach it.
# The Dashboard must hold the same value (tyk_api_config.secret): on Docker Self-Managed and
# the MDCB control plane both containers read it from this one .env.
set -euo pipefail

FILE="${1:?usage: tools/set-gateway-secret.sh <env-file> [VARIABLE]}"
VAR="${2:-TYK_GW_SECRET}"
PUBLISHED="352d20ee67be67f6340b4c0605b044b7"

[ -f "${FILE}" ] || { echo "no such file: ${FILE} (create it first, e.g. cp .env.example .env)" >&2; exit 1; }
[[ "${VAR}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo "not a variable name: ${VAR}" >&2; exit 1; }
command -v openssl >/dev/null || { echo "openssl is required to generate the secret" >&2; exit 1; }

# The value as Compose and `source` read it: after the first '=', up to a whitespace-led comment.
current="$(sed -n "s/^${VAR}=//p" "${FILE}" | tail -n 1 | sed -e 's/[[:space:]][[:space:]]*#.*$//' -e 's/[[:space:]]*$//')"
current="${current#"${current%%[![:space:]]*}"}"
current="${current%\"}"; current="${current#\"}"; current="${current%\'}"; current="${current#\'}"

if [ -n "${current}" ] && [ "${current}" != "${PUBLISHED}" ]; then
  echo "${VAR}: already set in ${FILE}, kept"
  exit 0
fi

secret="$(openssl rand -hex 32)"
tmp="$(mktemp "${FILE}.XXXXXX")"
trap 'rm -f "${tmp}"' EXIT
if grep -q "^${VAR}=" "${FILE}"; then
  # Replace every assignment, keeping any trailing comment on the line.
  awk -v var="${VAR}" -v val="${secret}" '
    index($0, var "=") == 1 {
      rest = substr($0, length(var) + 2)
      c = match(rest, /[ \t]+#/)
      print var "=" val (c ? substr(rest, c) : "")
      next
    }
    { print }' "${FILE}" > "${tmp}"
else
  { cat "${FILE}"; [ -z "$(tail -c 1 "${FILE}")" ] || echo; echo "${VAR}=${secret}"; } > "${tmp}"
fi
# Write back in place, so the file keeps its owner, mode and any symlink.
cat "${tmp}" > "${FILE}"
echo "${VAR}: generated in ${FILE} (value not shown)"
if [ "${current}" = "${PUBLISHED}" ]; then
  echo "  it replaced the old published value: if this deployment already stores certificates, follow" >&2
  echo "  \"Gateway API secret\" in docs/runtime.md before restarting, or they can no longer be read" >&2
fi
