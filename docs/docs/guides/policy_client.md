# Run the Policy Client

The policy client is what people use to work with the policy engine. One image, `mlcommons/pdo_base_client:v3`, holds both its parts:

- the **PDO client**: the Python libraries and the compiled contracts (wallets, issuers, policy agents, tokens) that create and call contracts on the policy engine;
- the **web app**, which the [tutorials](../tutorial.md) click through. It reads assets, credential types and policy cards from the registries, and when an owner registers an asset it starts the asset's guardian, in its own container.

## Requirements

- Linux with Docker.
- The [policy engine and the registries](policy_engine.md) running, on this machine or another. From whoever runs them you need their machine's address and the two files `networkcert.pem` and `site.toml`. Put the files in `~/policy_engine/`.
- This machine able to reach that one on ports 6600, 7001–7005, 7101–7105, 7201–7205, 8001 and 8002. Nothing needs to reach this machine.
- A checkout of this repository. Every command below runs from its `tools/` folder, with the address you were given:

```bash
cd policy_fabric/tools
ENGINE=<the address of the engine's machine>
```

## 1. Get the images

```bash
docker pull mlcommons/pdo_base_client:v3
docker pull mlcommons/toy_guardian:v3             # the download guardian
docker pull mlcommons/toy_inference_guardian:v3   # the inference guardian
docker pull mlcommons/pdo_fl_server:v3            # the FL server, for the inference tutorial
```

## 2. Create the users' keys

```bash
bash docker_generate_user_keys.sh
```

This writes a key pair per user into `/tmp/pdo_keys`: `user1` to `user5`, `data_owner`, `data_user`, `vc_issuer`, `hospital_a` and `hospital_b`. Each is one identity in the web app, and owns the wallets and contracts it creates. Running the script again replaces the keys, and the new ones cannot reach anything the old ones created.

## 3. Start the web app

The code calls the credential registry the *template registry*:

```bash
nohup bash docker_start_webapp.sh \
    --ledger-url http://$ENGINE:6600 \
    --cert-path ~/policy_engine/networkcert.pem \
    --site-toml ~/policy_engine/site.toml \
    --asset-registry-url http://$ENGINE:8001 \
    --template-registry-url http://$ENGINE:8002 > /tmp/pdo_webapp.log 2>&1 &
until curl -s -o /dev/null http://127.0.0.1:8000/ || ! kill -0 $! 2>/dev/null; do sleep 2; done
grep 'Bootstrap complete' /tmp/pdo_webapp.log || tail -n 20 /tmp/pdo_webapp.log
```

The app answers within a minute or two, and is ready if the `grep` then prints `Bootstrap complete.` If bootstrap fails, the app stops, and the end of its log says why. Open <http://127.0.0.1:8000>. The app listens on `127.0.0.1` only; to use a port other than 8000, set `WEBAPP_PORT`, for example `WEBAPP_PORT=8080 nohup bash docker_start_webapp.sh ...`.

The app runs in the container `policies_web_client`, from the copy of the web app in the image, not from your checkout. A container cannot start other containers, so `docker_start_webapp.sh` keeps running on the host and starts the guardians the app asks for. Their output goes to `tools/pdo_scratch/guardian_requests/guardian_deploy.log`.

??? note "On the host instead"
    `start_webapp.sh` takes the same arguments and runs your checkout's web app on the host, where it starts guardians itself (their output goes to `/tmp/pdo_scratch/guardian_run.log`). It needs Ubuntu 22.04, whose `/usr/bin/python3.10` the PDO client expects, and the client at `/pdo_install` and `/pdo-contracts`, copied out of the image:

    ```bash
    CID=$(docker create --entrypoint bash mlcommons/pdo_base_client:v3)
    sudo rm -rf /pdo_install /pdo-contracts
    sudo docker cp "$CID:/pdo_install"   /pdo_install
    sudo docker cp "$CID:/pdo-contracts" /pdo-contracts
    docker rm "$CID"
    sudo chown -R "$(id -u):$(id -g)" /pdo_install /pdo-contracts
    ```

## 4. Check it works

In the navbar, open **Identity** and pick `data_user`. The app creates that user's wallet, a contract on the engine, and **Wallets** then lists `data_user_wallet` with a `did:pdo:...` DID.

To check the PDO client against the engine without the web app, run the contracts' command-line test. It takes about two minutes and prints `All tests passed` near the end:

```bash
bash pdo_client/docker/run_cli.sh -i mlcommons/pdo_base_client:v3 \
    -c ~/policy_engine/networkcert.pem -s ~/policy_engine/site.toml \
    -H $ENGINE -l http://$ENGINE:6600 2>&1 | grep -v '^tput'
```

## Before the tutorials

The tutorials register files that this script writes into `/tmp`. The inference tutorial also needs the FL server, which must be up before any inference asset is registered:

```bash
bash make_tutorial_files.sh
nohup bash start_fl_server.sh > /tmp/pdo_fl_server.log 2>&1 &
```

Then follow the [download](../tutorial.md) or the [inference](../tutorial_inference.md) tutorial from Part 1, and after the download one, the [ethics approval](../tutorial_irb.md) one.

## When the policy engine restarts

The engine keeps its contracts, but each start gives its ledger a new `networkcert.pem`. Put the new one in `~/policy_engine/`, then copy it into the running app. Nothing needs restarting:

```bash
docker cp ~/policy_engine/networkcert.pem policies_web_client:/pdo_install/opt/pdo/etc/keys/ledger/networkcert.pem
```

With the app on the host, copy it to the same path there: `cp ~/policy_engine/networkcert.pem /pdo_install/opt/pdo/etc/keys/ledger/`.

## Stop

```bash
docker rm -f policies_web_client                    # docker_start_webapp.sh exits with it
docker rm -f pdo-guardian                           # the download guardian
docker ps -aq --filter name=pdo-inference-guardian | xargs -r docker rm -f
pkill -f "guardians/public/server.py"               # the public guardian, a process on the host
docker rm -f pdo-fl-server-7920                     # the FL server
```

With the app on the host, stop it with `pkill -f "webapp/manage.py runserver"`. A broader pattern, such as `manage.py runserver`, also stops the registries when they run on this machine.

!!! warning "Starting again starts clean"
    Both start scripts delete the app's database and its scratch folder. The contracts stay on the engine, but the app's names for wallets and issuers, and the session keys that decrypt downloads, are lost.

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `Not a file: ~/policy_engine/networkcert.pem` (or `site.toml`) | get the engine's two files from whoever runs it |
| the app stops before `Bootstrap complete.`, and `/tmp/pdo_webapp.log` ends with an error such as `ConnectTimeoutError` | this machine cannot reach the engine, or the engine is not running. Once `curl http://$ENGINE:7101/info` answers from here, start the app again |
| the Identity menu is empty | no keys in `/tmp/pdo_keys`: run step 2, then restart the app |
| every page fails, or creating a wallet fails | the app cannot reach the engine or a registry. From this machine, `curl http://$ENGINE:7101/info`, `curl http://$ENGINE:8001/api/assets/` and `curl http://$ENGINE:8002/api/policies/` must answer |
| pages that worked fail with `CERTIFICATE_VERIFY_FAILED` (`authority and subject key identifier mismatch`) for port 6600 | the engine restarted: give the app its new certificate, as [above](#when-the-policy-engine-restarts) |
| `Replication task failed for request number N`, or `contract response is invalid` | a storage service did not answer in time; see the [engine's troubleshooting](policy_engine.md#troubleshooting) |
