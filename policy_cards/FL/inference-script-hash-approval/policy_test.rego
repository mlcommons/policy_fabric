# Run with: opa test policy_cards/FL/inference-script-hash-approval/ -v
# These tests exercise Rego decisions and verification-task selection. Actual
# signature/issuer verification belongs to the policy agent contract, not OPA.
package subpolicy_test

import data.subpolicy

digest := "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

credential := {
	"type": "ScriptHashCredential",
	"issuer": "did:example:review-authority",
	"subject": "did:pdo:approved-application",
	"claims": {"scriptHash": digest},
	"index": 7,
}

base_input := {"policy_data": {}, "presentations": {"Script": [credential]}}

with_credentials(credentials) := {
	"policy_data": {},
	"presentations": {"Script": credentials},
}

denied_result := {
	"decision": false,
	"verification_tasks": [],
	"vc_supplied_verification_tasks": [],
	"operation": {"name": "do_inference", "parameters": {"script_digest": ""}},
}

test_requires_only_script_hash_credential if {
	subpolicy.requirements == {"Script": ["ScriptHashCredential"]}
}

test_allow_with_only_script_role_and_hash_credential if {
	subpolicy.result == {
		"decision": true,
		"verification_tasks": [{"index": 7}],
		"vc_supplied_verification_tasks": [],
		"operation": {"name": "do_inference", "parameters": {"script_digest": digest}},
	} with input as base_input
}

test_uses_global_credential_index if {
	other_index := object.union(credential, {"index": 21})
	result := subpolicy.result with input as with_credentials([other_index])
	result.decision == true
	result.verification_tasks == [{"index": 21}]
}

test_ignores_unrelated_credentials_and_flags_only_hash if {
	unrelated := {"type": "IntendedDataUseCredential", "claims": {}, "index": 0}
	result := subpolicy.result with input as with_credentials([unrelated, credential])
	result.decision == true
	result.verification_tasks == [{"index": 7}]
	result.operation.parameters.script_digest == digest
}

test_no_user_role_or_policy_data_required if {
	subpolicy.result.decision == true with input as {"presentations": {"Script": [credential]}}
}

test_deny_missing_or_empty_script_role if {
	every missing in [{}, {"presentations": {}}, {"presentations": {"Script": []}}] {
		subpolicy.result == denied_result with input as missing
	}
}

test_deny_malformed_script_role if {
	every role in [null, false, "Script", credential, {"entry": credential}] {
		subpolicy.result == denied_result with input as {"presentations": {"Script": role}}
	}
}

test_deny_hash_credential_in_wrong_role if {
	subpolicy.result == denied_result with input as {"presentations": {"User": [credential]}}
}

test_deny_wrong_credential_type if {
	wrong_type := object.union(credential, {"type": "IntendedDataUseCredential"})
	subpolicy.result == denied_result with input as with_credentials([wrong_type])
}

test_deny_missing_hash_claim if {
	every claims in [{}, {"otherHash": digest}, null, "hash"] {
		missing := object.union(object.remove(credential, {"claims"}), {"claims": claims})
		subpolicy.result == denied_result with input as with_credentials([missing])
	}
}

test_deny_missing_claims_field if {
	subpolicy.result == denied_result with input as with_credentials([object.remove(credential, {"claims"})])
}

test_deny_invalid_digest if {
	every invalid in [
		"",
		"sha256:abc",
		trim_prefix(digest, "sha256:"),
		replace(digest, "sha256:", "sha512:"),
		upper(digest),
		concat("", [digest, "0"]),
		concat("", [digest, "\n"]),
		replace(digest, "a", "g"),
		42,
		null,
		[digest],
	] {
		malformed := object.union(credential, {"claims": {"scriptHash": invalid}})
		subpolicy.result == denied_result with input as with_credentials([malformed])
	}
}

test_deny_missing_subject if {
	subpolicy.result == denied_result with input as with_credentials([object.remove(credential, {"subject"})])
}

test_deny_invalid_subject if {
	every subject in ["", null, 42] {
		malformed := object.union(credential, {"subject": subject})
		subpolicy.result == denied_result with input as with_credentials([malformed])
	}
}

test_deny_missing_verification_index if {
	subpolicy.result == denied_result with input as with_credentials([object.remove(credential, {"index"})])
}

test_deny_invalid_verification_index if {
	every index in [-1, 0.5, "7", null] {
		malformed := object.union(credential, {"index": index})
		subpolicy.result == denied_result with input as with_credentials([malformed])
	}
}

test_allow_zero_verification_index if {
	first := object.union(credential, {"index": 0})
	result := subpolicy.result with input as with_credentials([first])
	result.decision == true
	result.verification_tasks == [{"index": 0}]
}

test_deny_conflicting_hash_credentials if {
	other := object.union(credential, {
		"claims": {"scriptHash": "sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"},
		"index": 8,
	})
	subpolicy.result == denied_result with input as with_credentials([credential, other])
	subpolicy.result == denied_result with input as with_credentials([other, credential])
}

test_deny_duplicate_hash_credentials if {
	duplicate := object.union(credential, {"index": 8})
	subpolicy.result == denied_result with input as with_credentials([credential, duplicate])
}

test_deny_hash_credentials_for_multiple_subjects if {
	other := object.union(credential, {"subject": "did:pdo:other-application", "index": 8})
	subpolicy.result == denied_result with input as with_credentials([credential, other])
}

test_deny_valid_and_malformed_hash_credentials if {
	malformed := object.union(object.remove(credential, {"claims"}), {"claims": {}, "index": 8})
	subpolicy.result == denied_result with input as with_credentials([credential, malformed])
}
