###############################################################################
# Primary outputs (id + arn)
###############################################################################

output "id" {
 description = "The ID (ARN) of the AWS Payment Cryptography key. Same value as arn — this resource's id and ARN are identical."
 value = aws_paymentcryptography_key.this.id
}

output "arn" {
 description = <<EOT
The ARN of the AWS Payment Cryptography key
(arn:aws:payment-cryptography:<region>:<account>:key/<key-id>). This is the
canonical cross-resource reference — wire it into key_arn on
aws_paymentcryptography_key_alias resources, IAM policy Resource elements
scoped to payment-cryptography actions, and the AWS Payment Cryptography Data
Plane KeyIdentifier argument for cryptographic operations.
EOT
 value = aws_paymentcryptography_key.this.arn
}

###############################################################################
# Key metadata — NEVER key material
#
# There is no output here (and none is possible) for the actual key material.
# For exportable = false keys, the key material never leaves the HSM boundary
# and AWS Payment Cryptography exposes no API to read it back — Terraform
# state for this resource contains only metadata (algorithm, class, usage,
# state, KCV), never plaintext or wrapped key bytes.
###############################################################################

output "key_check_value" {
 description = "The key check value (KCV) — a short, non-secret checksum used to confirm two parties hold the same key without exposing key material."
 value = aws_paymentcryptography_key.this.key_check_value
}

output "key_origin" {
 description = "Source of the key material (e.g. AWS_PAYMENT_CRYPTOGRAPHY for service-generated, EXTERNAL for imported)."
 value = aws_paymentcryptography_key.this.key_origin
}

output "key_state" {
 description = "State of the key (e.g. CREATE_COMPLETE, DELETE_PENDING). Useful for detecting a key mid-scheduled-deletion."
 value = aws_paymentcryptography_key.this.key_state
}

###############################################################################
# Aliases
###############################################################################

output "alias_names" {
 description = "Map of logical alias key (from var.aliases) => normalized alias name (alias/<name>) for every alias created."
 value = { for k, a in aws_paymentcryptography_key_alias.this: k => a.alias_name }
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the key, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_paymentcryptography_key.this.tags_all
}
