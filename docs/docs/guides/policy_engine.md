# Run the Policy Engine and the Registries

The policy engine and the two registries run on one machine. The [policy client](policy_client.md) can run on another, and is the only component that connects to them.

| Container | What it runs | Ports |
| --- | --- | --- |
| `ccf_container` | the engine's ledger, a one-node CCF network | 6600 |
| `services_container` | the engine's 5 provisioning, 5 enclave and 5 storage services | 7001–7005, 7101–7105, 7201–7205 |
| `asset_registry_container` | the asset registry: the assets anyone can use | 8001 |
| `template_registry_container` | the credential registry: the credential types, policy cards and policy components | 8002 |

The engine is a [Private Data Objects](https://github.com/hyperledger-labs/private-data-objects) (PDO) deployment. Contracts run on the enclave services, the ledger records them and every state change, and the storage services hold their state. The registries are toys, without authentication.

## Requirements

- Linux with Docker, as a user who can run `docker`.
- The ports above free, and reachable from the policy client's machine. Nothing here connects to that machine.
- A checkout of this repository. Every command below runs from its `tools/` folder, with `IP` set to this machine's address as the policy client's machine reaches it:

```bash
cd policy_fabric/tools
IP=$(hostname -I | awk '{print $1}')
```

That is the first address `hostname -I` lists; if the client reaches this machine at another one, use that. Keep using it: the engine's services stay tied to the address they first started on.

## 1. Get the images

```bash
docker pull mlcommons/pdo_ledger:v3
docker pull mlcommons/pdo_services:v3
docker pull mlcommons/pdo_toy_asset_registry:v3
docker pull mlcommons/pdo_toy_template_registry:v3
```

!!! warning "Use the same tag everywhere"
    The `:v3` images of the engine, the policy client and the guardians are built from one pdo-contracts revision. A client and an engine from different revisions fail at the first contract they create, with an error that does not mention versions.

## 2. Start

```bash
bash docker_start_policy_engine.sh --interface $IP
bash docker_start_registries.sh --interface $IP
```

Each script returns once all it started answers, the engine within a minute or two, or fails with the end of a container's log. The credential registry loads the credential types in `credentials/`, the policy cards in `policy_cards/` and the policy components in `policy_components/`; to add one, add its file or folder there and run the second script again.

## 3. Give the policy client what it needs

Send whoever runs the [policy client](policy_client.md) this machine's address, `$IP`, and two files:

| File | What it is |
| --- | --- |
| `/tmp/pdo_ledger/ccf/keys/networkcert.pem` | the ledger's TLS certificate |
| `/tmp/pdo_services/services/etc/site.toml` | the address of every provisioning, enclave and storage service |

For example, collect them in one folder and send that:

```bash
mkdir -p ~/policy_engine
cp /tmp/pdo_ledger/ccf/keys/networkcert.pem /tmp/pdo_services/services/etc/site.toml ~/policy_engine/
```

The client trusts the ledger by its certificate, so send it over a channel you trust.

## Stop and start again

```bash
bash docker_stop_policy_engine.sh
docker rm -f asset_registry_container template_registry_container
```

To start again, including after a reboot, run step 2. The engine keeps its contracts, wallets, issuers and policies in Docker volumes, and the asset registry its list of assets, so a start carries on with them. Each start gives the ledger a new `networkcert.pem`: send it to the client again. `site.toml` stays the same.

To start over empty, run `bash docker_reset_policy_engine.sh`, then step 2. It deletes what the engine holds, and the asset registry with its list, whose assets name the engine's contracts.

## Logs

```bash
docker logs ccf_container                             # the ledger
docker logs services_container                        # the services' start
bash pdo_client/docker/show_eservice_logs.sh -e 1     # enclave service 1
docker logs asset_registry_container                  # and template_registry_container
```

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `ccf_container is running. Stop the engine first` | the engine is already running |
| `These services were created for another address than ...` | start with the address of the first start, or reset the engine |
| `interface ... appears to be in use` | something else listens on port 6600 |
| both scripts succeed, but `curl http://$IP:7101/info` hangs from the client's machine | a firewall between the machines blocks the ports above |
| a storage service stops answering (`curl http://$IP:720N/info` hangs) and clients fail with `Replication task failed` or `contract response is invalid` | a known PDO storage service hang under load; stop and start the engine |
