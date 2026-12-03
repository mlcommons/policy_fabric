# Run the Policy Client

The policy client is what people use to work with the policy engine. It has two parts, built into one image, `mlcommons/pdo_base_client:v2`:

- the **PDO client**: the Python libraries and the compiled contracts (wallets, issuers, policy agents, tokens) that create and call contracts on the [policy engine](policy_engine.md);
- the **web app**: a Django app on port 8000, which is what the [tutorials](../tutorial.md) click through.

The web app reads assets from the [asset registry](asset_registry.md) and credential types and policy cards from the [credential registry](credential_registry.md). When an owner registers an asset, it also starts the asset's guardian, in its own container.

## Requirements

- Linux with Docker.
- The [policy engine](policy_engine.md), the [asset registry](asset_registry.md) and the [credential registry](credential_registry.md) running, each on this machine or on another. From whoever runs them you need:
    - the engine's address and its two files, `networkcert.pem` and `site.toml` (step 4 of [its guide](policy_engine.md)). Put the files in `~/policy_engine/`;
    - the asset registry's URL;
    - the credential registry's URL.
- This machine able to reach the engine on its ports (6600, 7001–7005, 7101–7105 and 7201–7205) and the registries on theirs (8001 and 8002).
- Port 8000 free.
- A checkout of this repository. Every command below runs from its `tools/` folder, with the addresses you were given:

```bash
cd policy_fabric/tools
ENGINE=<the engine's address>
ASSET_REGISTRY=<the asset registry's URL>             # http://<its address>:8001
CREDENTIAL_REGISTRY=<the credential registry's URL>   # http://<its address>:8002
```

A component that runs on this machine as well has this machine's address. If the engine is one of them, copy its two files into `~/policy_engine/` all the same, as step 4 of its guide does.

## 1. Get the images

Pull the client, and the guardian images the web app starts, from Docker Hub:

```bash
docker pull mlcommons/pdo_base_client:v2
docker pull mlcommons/toy_guardian:v2
docker pull mlcommons/toy_inference_guardian:v2
```

`toy_guardian` is the download guardian and `toy_inference_guardian` the inference guardian. The app starts one when an owner registers an asset; pulling them now keeps that registration from waiting on a large download.

!!! warning "The image carries a copy of the web app"
    The web app [in a container](#in-a-container) runs the copy inside the image, not your checkout: changes to `tools/pdo_client/webapp` do not reach it. The web app [on the host](#on-the-host) always runs your checkout's code.

## 2. Create the users' keys

```bash
bash docker_generate_user_keys.sh
```

This writes a key pair per user into `/tmp/pdo_keys`: `user1` to `user5`, `data_owner`, `data_user`, `vc_issuer`, `hospital_a` and `hospital_b`. Each key pair is one identity in the web app.

!!! warning "The keys are the identities"
    The script deletes `/tmp/pdo_keys` before writing new keys. Wallets and contracts belong to the key that created them, so after new keys the web app cannot reach anything the old keys created.

## 3. Start the web app

Use one of the two ways below. Both run the same app against the same engine and registries, named by the same arguments. The code calls the credential registry the *template registry*, hence `--template-registry-url`.

### In a container

Nothing to install on the host:

```bash
nohup bash docker_start_webapp.sh \
    --ledger-url http://$ENGINE:6600 \
    --cert-path ~/policy_engine/networkcert.pem \
    --site-toml ~/policy_engine/site.toml \
    --asset-registry-url $ASSET_REGISTRY \
    --template-registry-url $CREDENTIAL_REGISTRY > /tmp/pdo_webapp.log 2>&1 &
```

The web app runs in the container `policies_web_client`. A container cannot start other containers, so when the app needs a guardian it writes the command into `tools/pdo_scratch/guardian_requests/`, and `docker_start_webapp.sh`, which keeps running on the host, runs it. The guardians' output goes to `tools/pdo_scratch/guardian_requests/guardian_deploy.log`.

### On the host

The web app runs on the host and starts guardians itself. It needs the PDO client installed at `/pdo_install` and `/pdo-contracts`. Copy them out of the image. This works on Ubuntu 22.04 only, because the client's Python environment expects the host's `/usr/bin/python3.10`:

```bash
CID=$(docker create --entrypoint bash mlcommons/pdo_base_client:v2)
sudo rm -rf /pdo_install /pdo-contracts
sudo docker cp "$CID:/pdo_install"   /pdo_install
sudo docker cp "$CID:/pdo-contracts" /pdo-contracts
docker rm "$CID"
sudo chown -R "$(id -u):$(id -g)" /pdo_install /pdo-contracts
```

Then start it:

```bash
nohup bash start_webapp.sh \
    --ledger-url http://$ENGINE:6600 \
    --cert-path ~/policy_engine/networkcert.pem \
    --site-toml ~/policy_engine/site.toml \
    --asset-registry-url $ASSET_REGISTRY \
    --template-registry-url $CREDENTIAL_REGISTRY > /tmp/pdo_webapp.log 2>&1 &
```

The guardians' output goes to `/tmp/pdo_scratch/guardian_run.log`.

### When it is ready

Either way, the app answers on port 8000 within a minute or two. It is ready if its log then says `Bootstrap complete.`:

```bash
until curl -s -o /dev/null http://127.0.0.1:8000/; do sleep 2; done
grep 'Bootstrap complete' /tmp/pdo_webapp.log
```

If the `grep` prints nothing, the app answers but could not register the engine's services: see [Troubleshooting](#troubleshooting).

Open <http://127.0.0.1:8000>. The app listens on `127.0.0.1` only. To use another port, set `WEBAPP_PORT`, for example `WEBAPP_PORT=8080 nohup bash docker_start_webapp.sh ...`.

## 4. Check it works

1. In the navbar, open **Identity** and pick `data_user`. The app creates that user's wallet, a contract on the engine, and shows *Creating your wallet* while it does.
2. Open **Wallets**. `data_user_wallet` is listed with a `did:pdo:...` DID.

To check the PDO client against the engine without the web app, run the contracts' own command-line test in a throwaway container. It takes about two minutes and prints `All tests passed` near the end:

```bash
bash pdo_client/docker/run_cli.sh \
    -i mlcommons/pdo_base_client:v2 \
    -c ~/policy_engine/networkcert.pem \
    -s ~/policy_engine/site.toml \
    -H $ENGINE -l http://$ENGINE:6600 2>&1 | grep -v '^tput'
```

## Before the tutorials

The tutorials register files that this script writes into `/tmp`. The inference tutorial also needs the FL server, which must be up before any inference asset is registered:

```bash
bash make_tutorial_files.sh
nohup bash start_fl_server.sh > /tmp/pdo_fl_server.log 2>&1 &
```

Then follow the [download](../tutorial.md) or the [inference](../tutorial_inference.md) tutorial from Part 1. Stop the FL server with `docker rm -f pdo-fl-server-7920`.

## Stop

In a container:

```bash
docker rm -f policies_web_client
```

`docker_start_webapp.sh` exits once the container is gone.

On the host:

```bash
pkill -f "webapp/manage.py runserver"
```

Use this exact pattern. A broader one, such as `manage.py runserver`, also matches the registries' servers inside their containers and stops them.

The guardians the app started keep running. Stop them with:

```bash
docker rm -f pdo-guardian
docker ps -aq --filter name=pdo-inference-guardian | xargs -r docker rm -f
pkill -f "guardians/public/server.py"
```

The first is the download guardian, the second the inference guardians and their FL clients, and the third the public guardian, which runs as a plain process on the host.

!!! warning "Starting again starts clean"
    Both start scripts delete the app's database and its scratch folder (`tools/pdo_scratch` in a container, `/tmp/pdo_scratch` on the host) before they start. The contracts themselves stay on the engine, but the app's names for wallets and issuers, and the session keys used to decrypt downloads, are lost.

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `Not a file: ~/policy_engine/networkcert.pem` (or `site.toml`) | get the engine's two files from whoever runs it ([policy engine](policy_engine.md), step 4) |
| no `Bootstrap complete.` in `/tmp/pdo_webapp.log`, and an error for `$ENGINE` such as `ConnectTimeoutError` | this machine cannot reach the engine on its ports, or the engine is not running. Once `curl http://$ENGINE:7101/info` answers from this machine, [stop](#stop) the app and start it again |
| `No PDO client at PDO_INSTALL_ROOT=/pdo_install` | on the host, copy the client out of the image first (step 3) |
| the Identity menu is empty | no keys in `/tmp/pdo_keys`; run step 2, then restart the app |
| every page fails, or creating a wallet fails | the app cannot reach the engine or a registry; read `/tmp/pdo_webapp.log`. From this machine, `curl http://$ENGINE:7101/info`, `curl $ASSET_REGISTRY/api/assets/` and `curl $CREDENTIAL_REGISTRY/api/policies/` must all answer |
| the app worked, then every contract it creates fails | the engine was restarted: it is a new network with a new certificate. Get its new files, then restart the app (step 3) |
| `Replication task failed for request number N` | a storage service did not answer in time; see the [policy engine](policy_engine.md#troubleshooting) guide |
