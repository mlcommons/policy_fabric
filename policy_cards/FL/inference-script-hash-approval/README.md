# FL-SH — Script Hash Approval

**Rule type:** Permission (constraint) · **Outcomes:** allow / deny

Authorize an application using only a trusted `ScriptHashCredential`. This
policy uses the existing `do_inference` Guardian operation, which authorizes
execution of approved bytes. It can be used for an FL training application as
well as an inference script; the FL framework runs the application.

## Requirements

```json
{"Script": ["ScriptHashCredential"]}
```

Present exactly one `ScriptHashCredential` in the `Script` role, with a nonempty
subject identifying the application and a `scriptHash` of the form
`sha256:<64 lowercase hexadecimal characters>`. Other credential types are
ignored. Multiple hash credentials, including duplicates, are denied so the
policy never selects an arbitrary approval. Use a presentation containing the
one approval for the intended application.

No `User` role, channel key, intended-use credential, or policy data is required.
The [policy data template](policy_data_schema.json) is `{}`.

## Trust and enforcement

The Rego result selects the hash credential by its global `index` in
`verification_tasks`. The **policy agent contract** verifies that credential's
signature against an issuer registered as trusted for `ScriptHashCredential`.
A Rego `decision: true` alone is not an authorization: failed credential
verification must prevent the contract from issuing a policy decision.

The resulting capability carries:

```json
{
  "name": "do_inference",
  "parameters": {"script_digest": "sha256:<approved application digest>"}
}
```

The real Guardian validates the capability and compares its digest with the
digest measured by the FL framework. The framework must enforce the response
before executing the application. The Guardian does not run training or inspect
the dataset. This policy approves the measured artifact; it does not attest to
runtime behavior, external dependencies, or data-use restrictions.

## Minimal setup

1. Refresh the template registry using its existing `python manage.py seed_templates`
   command in the configured registry environment. It discovers this folder as
   **`FL-INFERENCE-SCRIPT-HASH-APPROVAL`**.
2. The data owner selects that policy for its registered data asset, uses `{}`
   for policy data, and registers the review authority's issuer DID as trusted
   for `ScriptHashCredential`. Select only this policy for the minimal flow;
   attaching other policies also requires satisfying their conditions.
3. Freeze the application bytes that the framework will actually distribute.
   Create/select the Script identity for that artifact. The review authority
   reviews those bytes and issues a `ScriptHashCredential` to that identity with
   their SHA-256 digest in `scriptHash`, including the `sha256:` prefix. See the
   [existing issuer workflow](../../../docs/docs/tutorial_inference.md#22-issue-the-scripthashcredential).
4. Request a capability using that identity as the `Script` role. Submit the
   same application bytes with the capability. Changing or repacking the
   artifact after approval can change its digest and cause Guardian rejection.

For NVFlare, the measured artifact is each frozen **client application ZIP**,
including its code, configuration and included signatures. The credential must
approve that ZIP, not just a source file inside it. An issuer such as a
federation's review team can be trusted by each site; no organization or issuer
is hardcoded into this policy.

Expected live outcomes are: trusted approval and matching bytes permit
execution; a missing credential or failed issuer/signature verification prevents
capability issuance; modified bytes are rejected by the Guardian.

## Tests

From the repository root:

```bash
opa test policy_cards/FL/inference-script-hash-approval/ -v
./policy_cards/run_tests.sh
```

The unit tests cover evidence selection, digest validation, missing/malformed
credentials, ambiguity, and the exact verification task and operation emitted.
They do not exercise PDO signature verification, encrypted capabilities, or a
live Guardian. Those checks require a configured PDO deployment. This policy
has not yet been validated in a full PDO-backed NVFlare run.
