# Run the Policy Engine

The policy engine is where policy objects run. It is a [Private Data Objects](https://github.com/hyperledger-labs/private-data-objects) (PDO) deployment in two containers:

| Container | What it runs | Ports |
| --- | --- | --- |
| `ccf_container` | the ledger, a one-node CCF network | 6600 |
| `services_container` | 5 provisioning services, 5 enclave services, 5 storage services | 7001–7005, 7101–7105, 7201–7205 |

Contracts run on the enclave services. The ledger records the enclaves, the contracts and every state change, and the storage services hold contract state.

## Requirements

- Linux with Docker, as a user who can run `docker`. Both containers use host networking.
- The ports above free.
- A checkout of this repository. Every command below runs from its `tools/` folder:

```bash
cd policy_fabric/tools
```

## 1. Get the images

The scripts run `mlcommons/pdo_ledger:v2` and `mlcommons/pdo_services:v2`. Check that you have them:

```bash
docker image inspect mlcommons/pdo_ledger:v2 mlcommons/pdo_services:v2 > /dev/null && echo ok
```

If that fails, build them. The build compiles PDO's ledger application and its services, which takes a while:

```bash
bash policy_engine/build_pdo_images.sh \
    --ledger-image mlcommons/pdo_ledger:v2 \
    --services-image mlcommons/pdo_services:v2 \
    --repository https://github.com/mlcommons/pdo-contracts \
    --branch a4323c18a2f9dc3e54652c0a08c9692b2d13dacc
```

!!! warning "One pdo-contracts revision for everything"
    The revision is the one pinned at the top of `docker_build_all.sh`. Build the [policy client](policy_client.md) image from the same revision. A client and an engine built from different revisions fail at the first contract they create, with an error that does not mention versions.

## 2. Start

If an engine is already running, [stop it](#stop) first. Then:

```bash
rm -rf /tmp/pdo_ledger /tmp/pdo_services
nohup bash docker_start_policy_engine.sh > /tmp/pdo_engine.log 2>&1 &
```

The script clears those two folders as well, but clearing them before it runs keeps the wait below from finding the previous run's files. It starts the ledger first, waits for its certificate, then starts the services. It uses the first address of `hostname -I` for both containers. Wait until the services have written the site file, usually under a minute:

```bash
until [ -f /tmp/pdo_services/services/etc/site.toml ]; do sleep 5; done
```

These two files are what every client and guardian needs:

| File | What it is |
| --- | --- |
| `/tmp/pdo_ledger/ccf/keys/networkcert.pem` | the ledger's TLS certificate |
| `/tmp/pdo_services/services/etc/site.toml` | the address of every enclave, provisioning and storage service |

## 3. Check it works

The ledger reports `"service_status":"Open"`:

```bash
IP=$(hostname -I | awk '{print $1}')
curl -s --cacert /tmp/pdo_ledger/ccf/keys/networkcert.pem https://$IP:6600/node/network
```

All 15 services answer `200`:

```bash
for p in 7001 7002 7003 7004 7005 7101 7102 7103 7104 7105 7201 7202 7203 7204 7205; do
    echo "$p $(curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://$IP:$p/info)"
done
```

To check that contracts can be created, run the [policy client](policy_client.md)'s command-line test.

## Logs

```bash
tail -f /tmp/pdo_engine.log                                   # both containers' output
docker exec services_container ls /project/pdo/run/opt/pdo/logs
bash pdo_client/docker/show_eservice_logs.sh -e 1             # enclave service 1
```

## Stop

```bash
docker rm -f ccf_container services_container
```

!!! danger "Stopping erases the engine"
    The ledger and the services keep their data inside their containers, which are removed when they stop. `docker_start_policy_engine.sh` also clears `/tmp/pdo_ledger` and `/tmp/pdo_services` before it starts. Every start is therefore a new, empty network with a new certificate: contracts, wallets, issuers and policies created before are gone. Restart the [policy client](policy_client.md) and the guardians after the engine.

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `/tmp/pdo_engine.log` says `The container name "/ccf_container" is already in use`, and `site.toml` never appears | the previous engine is still up; stop it, then start again |
| `interface ... appears to be in use` | something else listens on port 6600 |
| a storage service stops answering (`curl http://$IP:720N/info` hangs) and clients fail with `Replication task failed` | a known PDO storage service hang under load; restart the engine |
