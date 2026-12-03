# !/bin/bash
set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

SERVICES_WS=""
LEDGER_CERT_PATH=""
PDO_LEDGER_URL=""
PDO_SERVICES_IMAGE=""
INTERFACE=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Start the PDO services container, and return. The services keep their
configuration, keys and data in the Docker volumes pdo_services_etc,
pdo_services_keys and pdo_services_data: a start restarts the services an
earlier one created there (see services_entrypoint.sh).

Options:
  -w, --workspace DIR      Services workspace dir (required)
  -c, --cert-path PATH     Ledger cert path to copy in (required)
  -l, --ledger-url URL     Ledger URL (required)
  -i, --image IMAGE        Services image to run (required)
  -n, --interface IFACE    Host network interface (required)
  -h, --help               Show this help and exit
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -w|--workspace)  SERVICES_WS="$2"; shift 2 ;;
        -c|--cert-path)  LEDGER_CERT_PATH="$2"; shift 2 ;;
        -l|--ledger-url) PDO_LEDGER_URL="$2"; shift 2 ;;
        -i|--image)      PDO_SERVICES_IMAGE="$2"; shift 2 ;;
        -n|--interface)  INTERFACE="$2"; shift 2 ;;
        -h|--help)       usage; exit 0 ;;
        *)               echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    esac
done

# Required arguments
[ -n "$PDO_LEDGER_URL" ]             || { echo "Missing required option: -l/--ledger-url" >&2; usage >&2; exit 1; }
[ -n "$PDO_SERVICES_IMAGE" ]         || { echo "Missing required option: -i/--image" >&2; usage >&2; exit 1; }
[ -n "$INTERFACE" ] || { echo "Missing required option: -n/--interface" >&2; usage >&2; exit 1; }
[ -n "$SERVICES_WS" ] || { echo "Missing required option: -w/--workspace" >&2; usage >&2; exit 1; }
[ -n "$LEDGER_CERT_PATH" ] || { echo "Missing required option: -c/--cert-path" >&2; usage >&2; exit 1; }

# Cleanup. As with the ledger, the container writes into this directory as its
# own uid (1000), which is not necessarily the host user's.
rm -rf ${SERVICES_WS}
mkdir -p ${SERVICES_WS}/services/etc
mkdir -p ${SERVICES_WS}/ccf/keys

# Copy ledger keys
cp -r $LEDGER_CERT_PATH ${SERVICES_WS}/ccf/keys/
chmod -R 0777 ${SERVICES_WS}

# Run services. Not --rm: a container that stops on an error keeps its log.
docker run -d --network host --name services_container \
    --volume ${SERVICES_WS}:/project/pdo/xfer/ \
    --volume pdo_services_etc:/project/pdo/run/opt/pdo/etc \
    --volume pdo_services_keys:/project/pdo/run/opt/pdo/keys \
    --volume pdo_services_data:/project/pdo/run/opt/pdo/data \
    --volume $SCRIPT_DIR/services_entrypoint.sh:/project/pdo/services_entrypoint.sh:ro \
    --entrypoint bash $PDO_SERVICES_IMAGE /project/pdo/services_entrypoint.sh "$INTERFACE" "$PDO_LEDGER_URL" > /dev/null
