set -e
#
# Stop the policy engine. Its state stays in its Docker volumes, and the next
# docker_start_policy_engine.sh carries on from it. The ledger comes back with
# a new networkcert.pem, which the policy client has to be given.

for container in ccf_container services_container; do
    if docker container inspect $container > /dev/null 2>&1; then
        docker rm -f $container > /dev/null
    fi
done
