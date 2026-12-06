package main

import rego.v1

managed_resource_types := {"aws_s3_bucket", "aws_security_group"}

public_access_flags := {
	"block_public_acls",
	"block_public_policy",
	"ignore_public_acls",
	"restrict_public_buckets",
}

planned_resources contains resource if {
	some resource in input.resource_changes
	object.get(resource, "mode", "managed") == "managed"
	is_object(resource.change.after)
}

allows_ssh(rule) if {
	rule.protocol in {"-1", -1, "all"}
}

allows_ssh(rule) if {
	rule.protocol in {"tcp", "6", 6}
	rule.from_port <= 22
	rule.to_port >= 22
}

deny contains msg if {
	some resource in planned_resources
	resource.type == "aws_security_group"
	some rule in resource.change.after.ingress
	"0.0.0.0/0" in rule.cidr_blocks
	allows_ssh(rule)
	msg := sprintf("%s allows SSH from 0.0.0.0/0", [resource.address])
}

deny contains msg if {
	some resource in planned_resources
	resource.type in managed_resource_types
	object.get(resource.change.after, ["tags", "ManagedBy"], null) != "Terraform"
	msg := sprintf("%s must have the tag ManagedBy = Terraform", [resource.address])
}

deny contains msg if {
	some resource in planned_resources
	resource.type == "aws_s3_bucket_public_access_block"
	some flag in public_access_flags
	object.get(resource.change.after, flag, false) != true
	msg := sprintf("%s must set %s to true", [resource.address, flag])
}
