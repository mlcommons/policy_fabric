# Run the Asset Registry

The asset registry is a list of assets that anyone can read. Each entry has a name, a DID (`did:pdo:<contract id>`) and free-form metadata. The [policy client](policy_client.md) adds an entry when an owner registers an asset, with the guardian's address and type in the metadata, and reads the list to show the assets a requester can use.

It is a small Django app with SQLite, in `tools/asset_registry/`. It is a toy: there is no authentication.

## Requirements

- Docker, or Python 3.10+ to run it without Docker.
- Port 8001 free.
- A checkout of this repository. Every command below runs from its `tools/` folder:

```bash
cd policy_fabric/tools
IP=$(hostname -I | awk '{print $1}')
```

The registry binds to `$IP` so that the policy client can reach it whether the client runs in a container or not.

## 1. Get the image

```bash
docker image inspect mlcommons/pdo_toy_asset_registry:v2 > /dev/null && echo ok
```

If that fails, build the image (under a minute):

```bash
bash asset_registry/build.sh --image mlcommons/pdo_toy_asset_registry:v2
```

## 2. Start

```bash
nohup bash asset_registry/run_docker.sh \
    --image mlcommons/pdo_toy_asset_registry:v2 \
    --interface $IP --port 8001 > /tmp/pdo_asset_registry.log 2>&1 &
```

The container is named `asset_registry_container`. `docker_start_registries.sh` starts this registry and the [credential registry](credential_registry.md) together, with the same settings.

??? note "Without Docker"
    ```bash
    python3 -m venv /tmp/asset_registry_venv
    source /tmp/asset_registry_venv/bin/activate
    pip install -r asset_registry/requirements.txt
    nohup bash asset_registry/run.sh --interface $IP --port 8001 > /tmp/pdo_asset_registry.log 2>&1 &
    ```

    The data stays in `asset_registry/db.sqlite3` across restarts. `bash asset_registry/cleanup.sh` stops the server and deletes it.

## 3. Check it works

```bash
curl -s http://$IP:8001/api/assets/
```

A new registry answers `[]`.

## API

| Request | Does |
| --- | --- |
| `GET /api/assets/` | list every asset |
| `POST /api/assets/` with `{"name", "did", "metadata"}` | add one; `name` and `did` are required, and a DID already listed is refused with `409` |
| `GET /api/assets/by_did/?did=<did>` | find one by DID |
| `GET /api/assets/<id>/` | read one |
| `PATCH /api/assets/<id>/` | change `name` or `did`, or merge keys into `metadata` |
| `DELETE /api/assets/<id>/` | remove one |

For example:

```bash
curl -s -X POST http://$IP:8001/api/assets/ \
    -H 'Content-Type: application/json' \
    -d '{"name": "demo", "did": "did:pdo:demo", "metadata": {"guardian_url": "http://localhost:7900"}}'
curl -s "http://$IP:8001/api/assets/by_did/?did=did:pdo:demo"
```

The Django admin is at `http://$IP:8001/admin/`, user `admin`, password `admin`.

## Stop

```bash
docker rm -f asset_registry_container
```

!!! warning "Stopping erases the list"
    The database lives inside the container, which is removed when it stops. A restarted registry is empty, while the assets' contracts and guardians may still exist.
