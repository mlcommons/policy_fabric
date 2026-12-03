# Policy Card — FL-SH (Script Hash Approval)

## 1  Identification

- **id:** `card.fl.inference-script-hash-approval`
- **version:** 1.0.0
- **status:** draft
- **title:** Script Hash Approval (FL-SH)
- **description:** Permit an application to run over a data asset when its digest
  is attested by an issuer the data owner trusts.
- **author:** Holger Roth

## 2  Scope & Target

- **target.asset:** the dataset exposed through an inference Guardian.
- **target.operations:** `do_inference`, authorizing application execution. The
  application may perform training or inference.
- **Out of scope:** requester identity, intended use, runtime behavior, external
  dependencies, and the contents of the dataset or returned results.

## 3  Version History

| Version | Date | Author | Status | Summary |
| --- | --- | --- | --- | --- |
| 1.0.0 | 2026-12-02 | Holger Roth | draft | Initial policy requiring only a trusted application digest credential. |

## 4  Summary & Intent

A review authority approves the exact application artifact by issuing a
`ScriptHashCredential` to its Script identity. Each data owner chooses whether
to trust that authority. The policy selects the credential for contract-side
verification and carries the approved digest into the capability. The Guardian
compares it with the framework's measurement before the framework runs the code.

## 5  Declarative Representation

```text
Permission: execute an application over the target dataset
  Evidence:
    - exactly one ScriptHashCredential in the Script role
    - a nonempty subject identifying the application
    - scriptHash is sha256:<64 lowercase hexadecimal characters>
  Contract verification:
    - verify that credential against a registered trusted issuer
  On grant:
    - issue a do_inference capability carrying the approved digest
  Before execution:
    - Guardian validates capability and matches the measured digest
    - FL framework enforces the decision
  Otherwise: denied
```

## 6  Associated Credentials

| Credential type | Role | Claims consumed | Required |
| --- | --- | --- | --- |
| `ScriptHashCredential` | `Script` | `scriptHash` | yes |

Multiple hash credentials are rejected, including duplicates. No other
credential type is required by this policy.

## 7  Reference Values Schema

```json
{}
```

Issuer trust is configured on the policy agent using its existing registration
mechanism. This card has no issuer list embedded in its Rego module or policy data.

## 8  Capability Granted

```json
{
  "name": "do_inference",
  "parameters": {"script_digest": "sha256:<approved application digest>"}
}
```

The framework must preserve the approved bytes and enforce the Guardian's
decision. For an archived application, the credential covers the whole archive.

## 9  Codified Representation

See [policy.rego](policy.rego), [policy_test.rego](policy_test.rego), and the
[setup and validation notes](README.md). Signature and issuer verification are
performed by the policy agent contract; the Rego module requests that
verification using the selected credential's global index.

## 10  Legal & Disclaimers

This is a reference policy for application approval, provided without warranty.
Approval of an artifact does not establish compliance with broader data-use or
runtime protection requirements. Full PDO-backed integration validation remains
pending.
