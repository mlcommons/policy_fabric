SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

LEDGER_URL=""
LEDGER_CERT_PATH=""
SITE_TOML_SOURCE=""
ASSET_REGISTRY_URL=""
TEMPLATE_REGISTRY_URL=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Run the webapp in a container on this machine.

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

rm -rf $SCRIPT_DIR/pdo_scratch
mkdir -p $SCRIPT_DIR/pdo_scratch


INTERFACE="$(hostname -I | awk '{print $1}')"
# 8000 is what the tutorial and the devcontainer's forwarded port expect;
# WEBAPP_PORT is for a host that already has something there.
bash pdo_client/docker/run_webapp.sh \
    --csrf-trusted-origins "${CSRF_TRUSTED_ORIGINS:-}" \
    --image mlcommons/pdo_base_client:v3 \
    --interface 127.0.0.1 \
    --port "${WEBAPP_PORT:-8000}" \
    --cert-path "$LEDGER_CERT_PATH" \
    --site-toml "$SITE_TOML_SOURCE" \
    --keys-folder /tmp/pdo_keys \
    --scratch $SCRIPT_DIR/pdo_scratch \
    --ledger-url "$LEDGER_URL" \
    --service-host $INTERFACE \
    --asset-registry-url "$ASSET_REGISTRY_URL" \
    --template-registry-url "$TEMPLATE_REGISTRY_URL"
    # --seed $SCRIPT_DIR/pdo_client/webapp/seeds/example_seed.py