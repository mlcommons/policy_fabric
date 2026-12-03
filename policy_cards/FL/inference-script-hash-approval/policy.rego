# FL-SH — Script Hash Approval
#
# Require only a ScriptHashCredential for one application. The policy agent
# verifies the selected credential's signature against its registered trusted
# issuer before issuing a policy decision. Rego selecting evidence is not itself
# proof of trust; the verification task below is required.
#
# The approved SHA-256 digest travels in the existing do_inference operation.
# The Guardian compares it with the digest measured by the FL framework.
# No User role, channel key, or data-use credential is required.

package subpolicy

import rego.v1

requirements := {"Script": ["ScriptHashCredential"]}

script_hash_creds := [c |
	credentials := input.presentations.Script
	is_array(credentials)
	some c in credentials
	c.type == "ScriptHashCredential"
]

default decision := false

decision if {
	# One credential makes the application and verification task unambiguous.
	count(script_hash_creds) == 1
	c := script_hash_creds[0]
	is_string(c.subject)
	c.subject != ""
	is_string(c.claims.scriptHash)
	regex.match("^sha256:[0-9a-f]{64}$", c.claims.scriptHash)

	# The contract supplies global indices, not positions within this role.
	is_number(c.index)
	c.index >= 0
	c.index == floor(c.index)
}

default script_digest := ""

script_digest := script_hash_creds[0].claims.scriptHash if decision

default verification_tasks := []

verification_tasks := [{"index": script_hash_creds[0].index}] if decision

result := {
	"decision": decision,
	"verification_tasks": verification_tasks,
	"vc_supplied_verification_tasks": [],
	"operation": {
		"name": "do_inference",
		"parameters": {"script_digest": script_digest},
	},
}
