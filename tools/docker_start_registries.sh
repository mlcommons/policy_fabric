set -e
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
INTERFACE=""

usage() {
    cat <<EOF
Usage: $(basename "$0") --interface ADDRESS

Start the asset registry (port 8001) and the template registry (port 8002) on
this machine, and return once both answer.

Options:
  -n, --interface ADDRESS  This machine's address, as the policy client's machine
                           reaches it. Both registries are published on it (required)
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

# The template registry seeds from the credential, card and component folders at
# the top of the policy_fabric tree (one level above this tools/ directory).
TMP_POLICIES_DIR="$( cd "$SCRIPT_DIR/.." && pwd )"
bash asset_registry/run_docker.sh \
    --image mlcommons/pdo_toy_asset_registry:v3 \
    --interface $INTERFACE \
    --port 8001
bash template_registry/run_docker.sh \
    --image mlcommons/pdo_toy_template_registry:v3 \
    --interface $INTERFACE \
    --port 8002 \
    --credentials-dir "$TMP_POLICIES_DIR/credentials" \
    --policy-cards-dir "$TMP_POLICIES_DIR/policy_cards" \
    --policy-components-dir "$TMP_POLICIES_DIR/policy_components"

# Wait for each to answer. If its container stops, or 180s pass, show the end of
# its log and fail.
for registry in "asset_registry_container http://$INTERFACE:8001/api/assets/" \
                "template_registry_container http://$INTERFACE:8002/api/policies/"; do
    set -- $registry
    deadline=$(( SECONDS + 180 ))
    until curl -sf -o /dev/null --max-time 5 "$2"; do
        if [ "$(docker inspect -f '{{.State.Running}}' $1)" != "true" ] || [ $SECONDS -ge $deadline ]; then
            echo "$1 does not answer on $2:" >&2
            docker logs --tail 30 $1 >&2
            exit 1
        fi
        sleep 2
    done
done
echo "The registries are ready: assets at http://$INTERFACE:8001, credentials at http://$INTERFACE:8002"
