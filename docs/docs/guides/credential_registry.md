# Run the Credential Registry

The credential registry publishes the vocabulary that policies and credentials share:

- **credential types**, one per JSON Schema in `credentials/` (for example `AffiliationCredential`), which the [policy client](policy_client.md) offers when an issuer signs a credential;
- **policy cards**, one per folder in `policy_cards/` that holds a `policy.rego`, which the policy client offers when an owner attaches a policy to an asset.

It is the Django app in `tools/template_registry/`, which the code calls the *template registry*. It is a toy: there is no authentication.

## Requirements

- Docker, or Python 3.10+ to run it without Docker.
- Port 8002 free, and reachable from the policy client's machine.
- A checkout of this repository. Every command below runs from its `tools/` folder, with `IP` set to this machine's address as the policy client's machine reaches it:

```bash
cd policy_fabric/tools
IP=$(hostname -I | awk '{print $1}')
```

That is the first address `hostname -I` lists; set `IP` to another of this machine's addresses if that is the one the policy client reaches. The registry binds to `$IP`.

## 1. Get the image

Pull it from Docker Hub:

```bash
docker pull mlcommons/pdo_toy_template_registry:v2
```

The image holds only the app. The credential types and policy cards are read from your checkout when the registry starts.

## 2. Start

```bash
nohup bash template_registry/run_docker.sh \
    --image mlcommons/pdo_toy_template_registry:v2 \
    --interface $IP --port 8002 \
    --credentials-dir ../credentials \
    --policy-cards-dir ../policy_cards > /tmp/pdo_template_registry.log 2>&1 &
```

The container is named `template_registry_container`. On start it loads both folders and logs a line for each type and card, then the totals:

```bash
grep seeded /tmp/pdo_template_registry.log
```

This prints `seeded N credential template(s)`, `seeded M policy template(s)` and `Template registry seeded.`

On a machine that also runs the [asset registry](asset_registry.md), `docker_start_registries.sh` starts both, with the same settings.

??? note "Without Docker"
    ```bash
    python3 -m venv /tmp/template_registry_venv
    source /tmp/template_registry_venv/bin/activate
    pip install -r template_registry/requirements.txt
    nohup bash template_registry/run.sh --interface $IP --port 8002 \
        --credentials-dir ../credentials \
        --policy-cards-dir ../policy_cards > /tmp/pdo_template_registry.log 2>&1 &
    ```

    `bash template_registry/cleanup.sh` stops the server and deletes its database.

## 3. Check it works

The server starts a few seconds after the `seeded` lines. The first command waits for it:

```bash
until curl -sf -o /dev/null http://$IP:8002/api/policies/; do sleep 2; done
curl -s http://$IP:8002/api/credentials/ | python3 -c 'import json, sys; print(len(json.load(sys.stdin)), "credential types")'
curl -s http://$IP:8002/api/policies/ | python3 -c 'import json, sys; print(len(json.load(sys.stdin)), "policy cards")'
```

The counts match the schemas in `credentials/` and the `policy.rego` files under `policy_cards/`.

## 4. Give the policy client its address

Send whoever runs the [policy client](policy_client.md) this registry's URL, `http://$IP:8002`.

## API

| Request | Does |
| --- | --- |
| `GET /api/credentials/` | list the credential types |
| `GET /api/credentials/<id>/` | read one |
| `POST /api/credentials/` with `{"template_type", "claims_schema"}` | add one; a type already listed is refused with `409` |
| `GET /api/policies/` | list the policy cards, each with its Rego, README and `policy_data_schema` |
| `GET /api/policies/<id>/` | read one |
| `POST /api/policies/` with `{"name", "policy_data_schema", "rego_source", "readme"}` | add one; a name already listed is refused with `409` |

A credential type is served as a claims template, not as the full schema: `AffiliationCredential` becomes `{"isMemberOf": "string", "typeOfMembership": "string"}`. A policy card is named after its folder, upper-cased, with `/` replaced by `-`: `policy_cards/FL/inference-disease-specific-research` is `FL-INFERENCE-DISEASE-SPECIFIC-RESEARCH`.

## Add a credential type or a policy card

Add the file or folder, then restart the registry with the start command above:

- a credential type is `credentials/<Name>.schema.json`, a JSON Schema whose `$id` is the type's name and whose `properties` are its claims;
- a policy card is a folder under `policy_cards/` with a `policy.rego`, and optionally a `README.md` and a `policy_data_schema.json`.

Loading is keyed by type and card name, so a restart also picks up edits to existing ones. Entries added with `POST` are not written to your checkout: with Docker they are lost when the registry stops; without Docker they stay in `template_registry/db.sqlite3` until `cleanup.sh` deletes it.

## Stop

```bash
docker rm -f template_registry_container
```

Nothing is lost that is in your checkout: the next start loads the same types and cards.
