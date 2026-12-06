package main

import rego.v1

bucket := {
	"address": "aws_s3_bucket.legacy_app",
	"type": "aws_s3_bucket",
	"change": {"after": {"tags": {"ManagedBy": "Terraform"}}},
}

public_access_block := {
	"address": "aws_s3_bucket_public_access_block.legacy_app",
	"type": "aws_s3_bucket_public_access_block",
	"change": {"after": {
		"block_public_acls": true,
		"block_public_policy": true,
		"ignore_public_acls": true,
		"restrict_public_buckets": true,
	}},
}

security_group(ingress) := {
	"address": "aws_security_group.legacy_web",
	"type": "aws_security_group",
	"change": {"after": {"tags": {"ManagedBy": "Terraform"}, "ingress": ingress}},
}

test_world_open_ssh if {
	every rule in [
		{"protocol": "tcp", "from_port": 22, "to_port": 22},
		{"protocol": "tcp", "from_port": 20, "to_port": 25},
		{"protocol": "-1", "from_port": 0, "to_port": 0},
	] {
		ingress := object.union(rule, {"cidr_blocks": ["0.0.0.0/0"]})
		violations := deny with input as {"resource_changes": [security_group([ingress])]}
		violations == {"aws_security_group.legacy_web allows SSH from 0.0.0.0/0"}
	}
}

test_missing_or_incorrect_managed_by_tag if {
	untagged_bucket := object.union(bucket, {"change": {"after": {"tags": null}}})
	mistagged_group := object.union(security_group([]), {"change": {"after": {"tags": {"ManagedBy": "Console"}}}})
	violations := deny with input as {"resource_changes": [untagged_bucket, mistagged_group]}
	violations == {
		"aws_s3_bucket.legacy_app must have the tag ManagedBy = Terraform",
		"aws_security_group.legacy_web must have the tag ManagedBy = Terraform",
	}
}

test_each_public_access_flag_is_required if {
	every flag in [
		"block_public_acls",
		"block_public_policy",
		"ignore_public_acls",
		"restrict_public_buckets",
	] {
		every after in [
			object.remove(public_access_block.change.after, [flag]),
			object.union(public_access_block.change.after, {flag: false}),
		] {
			resource := {
				"address": public_access_block.address,
				"type": public_access_block.type,
				"change": {"after": after},
			}
			violations := deny with input as {"resource_changes": [resource]}
			violations == {sprintf("aws_s3_bucket_public_access_block.legacy_app must set %s to true", [flag])}
		}
	}
}

test_compliant_plan if {
	ingress := [
		{"protocol": "tcp", "from_port": 22, "to_port": 22, "cidr_blocks": ["203.0.113.10/32"]},
		{"protocol": "tcp", "from_port": 443, "to_port": 443, "cidr_blocks": ["0.0.0.0/0"]},
		{"protocol": "udp", "from_port": 22, "to_port": 22, "cidr_blocks": ["0.0.0.0/0"]},
	]
	resources := [bucket, public_access_block, security_group(ingress)]
	violations := deny with input as {"resource_changes": resources}
	count(violations) == 0
}

test_ignores_deletions_and_data_sources if {
	deleted := object.union(bucket, {"change": {"actions": ["delete"], "after": null}})
	data_source := {
		"address": "data.aws_security_group.legacy_web",
		"mode": "data",
		"type": "aws_security_group",
		"change": {"after": {"tags": {}}},
	}
	violations := deny with input as {"resource_changes": [deleted, data_source]}
	count(violations) == 0
}
