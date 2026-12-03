set -e
INTERFACE=""

usage() {
    cat <<EOF
Usage: $(basename "$0") --interface ADDRESS

Start the ledger, then the services, on this machine, and return once all of them
answer. They keep their state in Docker volumes, so a start after a stop carries
on with the same contracts; docker_reset_policy_engine.sh deletes that state.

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

# A container left from an earlier start that stopped (an error, a reboot) goes;
# its state is in the volumes. A running one stays.
for container in ccf_container services_container; do
    if [ "$(docker inspect -f '{{.State.Running}}' $container 2>/dev/null)" = "true" ]; then
        echo "$container is running. Stop the engine first: bash docker_stop_policy_engine.sh" >&2
        exit 1
    fi
    if docker container inspect $container > /dev/null 2>&1; then
        docker rm $container > /dev/null
    fi
done

# Wait until a command succeeds, while CONTAINER runs. If it stops, or TIMEOUT
# seconds pass, show the end of its log and fail.
wait_for() {
    local container="$1" description="$2" timeout="$3"
    shift 3
    local deadline=$(( SECONDS + timeout ))
    until "$@"; do
        if [ "$(docker inspect -f '{{.State.Running}}' $container)" != "true" ]; then
            echo "$container stopped while waiting for $description:" >&2
            docker logs --tail 30 $container >&2
            exit 1
        fi
        if [ $SECONDS -ge $deadline ]; then
            echo "Gave up waiting for $description after ${timeout}s:" >&2
            docker logs --tail 30 $container >&2
            exit 1
        fi
        sleep 2
    done
}

# ports are always 7001 -> 7005, 7101 -> 7105, 7201 -> 7205
services_answer() {
    for port in 7001 7002 7003 7004 7005 7101 7102 7103 7104 7105 7201 7202 7203 7204 7205; do
        curl -sf -o /dev/null --max-time 5 http://$INTERFACE:$port/info || return 1
    done
}

rm -rf /tmp/pdo_ledger
rm -rf /tmp/pdo_services

mkdir -p /tmp/pdo_ledger
mkdir -p /tmp/pdo_services

bash policy_engine/run_ledger.sh \
    --image "mlcommons/pdo_ledger:v2" \
    --interface $INTERFACE \
    --port "6600" \
    --workspace /tmp/pdo_ledger

CERT_PATH="/tmp/pdo_ledger/ccf/keys/networkcert.pem"
wait_for ccf_container "the ledger" 600 test -f $CERT_PATH
bash policy_engine/run_services.sh \
    --image "mlcommons/pdo_services:v2" \
    --interface $INTERFACE \
    --ledger-url http://$INTERFACE:6600 \
    --workspace /tmp/pdo_services \
    --cert-path $CERT_PATH
wait_for services_container "the services" 600 services_answer

echo "The policy engine is ready at $INTERFACE. The policy client needs:"
echo "  $CERT_PATH"
echo "  /tmp/pdo_services/services/etc/site.toml"
