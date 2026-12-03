set -e
#
# Run the webapp on this machine, against a policy engine and registries that can
# be on other machines: the arguments name them.
#
# The counterpart of docker_start_webapp.sh, and the difference is worth knowing:
# a webapp running on the host has Docker, so it starts each guardian itself
# rather than writing the command out for a host-side watcher to run (see
# app/guardian_launcher.py). Everything else -- the ledger, the enclave services,
# the registries, the guardians it starts, the FL server -- is still in
# containers.
#
# The PDO client it drives is a bare-metal install: set PDO_INSTALL_ROOT and
# PDO_CONTRACTS_ROOT to point at one. The defaults are the paths the client image
# uses internally, which is also where onboarding.md has you extract a copy to.

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

LEDGER_URL=""
LEDGER_CERT_PATH=""
SITE_TOML_SOURCE=""
ASSET_REGISTRY_URL=""
TEMPLATE_REGISTRY_URL=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Run the webapp on this machine.

Options:
  -l, --ledger-url URL            The policy engine's ledger, http://<address>:6600 (required)
  -c, --cert-path PATH            The ledger's networkcert.pem, copied from the engine (required)
  -s, --site-toml PATH            The engine's site.toml, copied from the engine (required)
  -a, --asset-registry-url URL    The asset registry, http://<address>:8001 (required)
  -t, --template-registry-url URL The credential registry, http://<address>:8002 (required)
  -h, --help                      Show this help and exit
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -l|--ledger-url)            LEDGER_URL="$2"; shift 2 ;;
        -c|--cert-path)             LEDGER_CERT_PATH="$2"; shift 2 ;;
        -s|--site-toml)             SITE_TOML_SOURCE="$2"; shift 2 ;;
        -a|--asset-registry-url)    ASSET_REGISTRY_URL="$2"; shift 2 ;;
        -t|--template-registry-url) TEMPLATE_REGISTRY_URL="$2"; shift 2 ;;
        -h|--help)                  usage; exit 0 ;;
        *)                          echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    esac
done

[ -n "$LEDGER_URL" ]            || { echo "Missing required option: -l/--ledger-url" >&2; usage >&2; exit 1; }
[ -n "$LEDGER_CERT_PATH" ]      || { echo "Missing required option: -c/--cert-path" >&2; usage >&2; exit 1; }
[ -n "$SITE_TOML_SOURCE" ]      || { echo "Missing required option: -s/--site-toml" >&2; usage >&2; exit 1; }
[ -n "$ASSET_REGISTRY_URL" ]    || { echo "Missing required option: -a/--asset-registry-url" >&2; usage >&2; exit 1; }
[ -n "$TEMPLATE_REGISTRY_URL" ] || { echo "Missing required option: -t/--template-registry-url" >&2; usage >&2; exit 1; }

# The webapp's bootstrap only logs a warning when either is missing. Check first.
for f in "$LEDGER_CERT_PATH" "$SITE_TOML_SOURCE"; do
    [ -f "$f" ] || { echo "Not a file: $f (copy it from the policy engine's machine)" >&2; exit 1; }
done

export PDO_INSTALL_ROOT="${PDO_INSTALL_ROOT:-/pdo_install}"
export PDO_CONTRACTS_ROOT="${PDO_CONTRACTS_ROOT:-/pdo-contracts}"

[ -f "${PDO_INSTALL_ROOT}/bin/activate" ] || {
    echo "No PDO client at PDO_INSTALL_ROOT=${PDO_INSTALL_ROOT}." >&2
    echo "See onboarding.md for how to get one." >&2
    exit 1
}

SCRATCH_DIR="${SCRATCH_DIR:-/tmp/pdo_scratch}"
WEBAPP_PORT="${WEBAPP_PORT:-8000}"
MY_HOST="$(hostname -I | awk '{print $1}')"

# The FL server the Federated page offers first, and how a guardian container
# names that same server from inside itself. They differ because a container
# cannot reach a host-published port as "localhost"; run.sh maps in the host
# gateway alias for it.
export FL_SERVER_URL="${FL_SERVER_URL:-http://localhost:${FL_SERVER_PORT:-7920}}"
export FL_SERVER_URL_FROM_GUARDIAN="${FL_SERVER_URL_FROM_GUARDIAN:-http://host.docker.internal:${FL_SERVER_PORT:-7920}}"

bash "$SCRIPT_DIR/pdo_client/webapp/cleanup.sh" --scratch "$SCRATCH_DIR" || true

# Set WEBAPP_NORELOAD when something else is driving the app -- the browser test
# does. Editing a source file otherwise restarts the server under it and kills
# whatever flow was mid-request.
NORELOAD=()
[ -n "${WEBAPP_NORELOAD:-}" ] && NORELOAD=(--noreload)

bash "$SCRIPT_DIR/pdo_client/webapp/run.sh" \
    "${NORELOAD[@]}" \
    --interface "${WEBAPP_INTERFACE:-127.0.0.1}" \
    --port "$WEBAPP_PORT" \
    --cert-path "$LEDGER_CERT_PATH" \
    --site-toml "$SITE_TOML_SOURCE" \
    --keys-folder /tmp/pdo_keys \
    --scratch "$SCRATCH_DIR" \
    --ledger-url "$LEDGER_URL" \
    --service-host "$MY_HOST" \
    --asset-registry-url "$ASSET_REGISTRY_URL" \
    --template-registry-url "$TEMPLATE_REGISTRY_URL"
