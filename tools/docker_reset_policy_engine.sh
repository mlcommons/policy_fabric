set -e
#
# Stop the policy engine and delete its state: every contract, wallet, issuer and
# policy on it. The next docker_start_policy_engine.sh creates a new, empty
# network with new services.
#
# The asset registry goes too, with its list: its assets name contracts on this
# engine. The next docker_start_registries.sh starts it empty.

bash docker_stop_policy_engine.sh
if docker container inspect asset_registry_container > /dev/null 2>&1; then
    docker rm -f asset_registry_container > /dev/null
fi
docker volume rm -f pdo_ledger pdo_services_etc pdo_services_keys pdo_services_data pdo_asset_registry > /dev/null
