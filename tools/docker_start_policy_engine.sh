set -e
INTERFACE=""

usage() {
    cat <<EOF
Usage: $(basename "$0") --interface ADDRESS

Start the ledger, then the services, on this machine.

Options:
  -n, --interface ADDRESS  This machine's address, as the policy client's machine
                           reaches it. The ledger and every service bind to it,
                           and site.toml lists the services at it (required)
  -h, --help               Show this help and exit
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -n|--interface) INTERFACE="$2"; shift 2 ;;
        -h|--help)      usage; exit 0 ;;
        *)              echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    esac
done

[ -n "$INTERFACE" ] || { echo "Missing required option: -n/--interface" >&2; usage >&2; exit 1; }

rm -rf /tmp/pdo_ledger
rm -rf /tmp/pdo_services

mkdir -p /tmp/pdo_ledger
mkdir -p /tmp/pdo_services

bash policy_engine/run_ledger.sh \
    --image "mlcommons/pdo_ledger:v2" \
    --interface $INTERFACE \
    --port "6600" \
    --workspace /tmp/pdo_ledger &

CERT_PATH="/tmp/pdo_ledger/ccf/keys/networkcert.pem"
while [ ! -f $CERT_PATH ]; do
    sleep 1
done
# ports are always 7001 -> 7005, 7101 -> 7105, 7201 -> 7205
bash policy_engine/run_services.sh \
    --image "mlcommons/pdo_services:v2" \
    --interface $INTERFACE \
    --ledger-url http://$INTERFACE:6600 \
    --workspace /tmp/pdo_services \
    --cert-path $CERT_PATH &
sleep 15
