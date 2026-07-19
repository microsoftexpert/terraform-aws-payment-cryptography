###############################################################################
# Key configuration (required — the keystone's defining attributes)
###############################################################################

variable "key_attributes" {
 description = <<EOT
Role of the key, the algorithm it supports, and the cryptographic operations
allowed with the key. REQUIRED. FORCE-NEW in its entirety — AWS Payment
Cryptography does not support updating a key's algorithm, class, usage, or
modes of use in place; any change here destroys and recreates the key (a new
key ARN, new key material, and — for exportable = false keys — permanent loss
of the ability to decrypt anything sealed under the old key).

 - key_algorithm: Key algorithm used at creation. One of the symmetric
 (TDES_2KEY, TDES_3KEY, AES_128, AES_192, AES_256), HMAC
 (HMAC_SHA224, HMAC_SHA256, HMAC_SHA384, HMAC_SHA512),
 or asymmetric (RSA_2048, RSA_3072, RSA_4096,
 ECC_NIST_P256, ECC_NIST_P384, ECC_NIST_P521) families.
 Must be a valid combination with key_usage — see the
 "Understanding key attributes" table in the AWS Payment
 Cryptography user guide.
 - key_class: SYMMETRIC_KEY, PRIVATE_KEY, or PUBLIC_KEY.
 - key_usage: Cryptographic usage per TR-31 section A.5.2 (e.g.
 TR31_P0_PIN_ENCRYPTION_KEY for PIN translation,
 TR31_C0_CARD_VERIFICATION_KEY for CVV/CVV2,
 TR31_M7_HMAC_KEY for MAC generation/verification,
 TR31_K1_KEY_BLOCK_PROTECTION_KEY for key-encryption keys).
 - key_modes_of_use: Nested block of booleans restricting which operations
 the key may perform. Set ONLY the flags valid for the
 chosen key_usage (see the AWS Payment Cryptography "valid
 key attributes" reference) — the service rejects invalid
 combinations at create time. All default false:
 - decrypt: may decrypt data.
 - derive_key: may derive other keys (DUKPT/EMV MKEYs).
 - encrypt: may encrypt data.
 - generate: may generate card/PIN verification values.
 - no_restrictions: no restriction beyond key_usage itself.
 - sign: may sign (asymmetric SIGN keys only).
 - unwrap: may unwrap (decrypt) other keys.
 - verify: may verify card/PIN verification values / signatures.
 - wrap: may wrap (encrypt) other keys.

 key_attributes = {
 key_algorithm = "TDES_3KEY"
 key_class = "SYMMETRIC_KEY"
 key_usage = "TR31_P0_PIN_ENCRYPTION_KEY"
 key_modes_of_use = {
 encrypt = true
 decrypt = true
 wrap = true
 unwrap = true
 }
 }
EOT
 type = object({
 key_algorithm = string
 key_class = string
 key_usage = string
 key_modes_of_use = object({
 decrypt = optional(bool, false)
 derive_key = optional(bool, false)
 encrypt = optional(bool, false)
 generate = optional(bool, false)
 no_restrictions = optional(bool, false)
 sign = optional(bool, false)
 unwrap = optional(bool, false)
 verify = optional(bool, false)
 wrap = optional(bool, false)
 })
 })

 validation {
 condition = contains([
 "TDES_2KEY", "TDES_3KEY", "AES_128", "AES_192", "AES_256",
 "HMAC_SHA224", "HMAC_SHA256", "HMAC_SHA384", "HMAC_SHA512",
 "RSA_2048", "RSA_3072", "RSA_4096",
 "ECC_NIST_P256", "ECC_NIST_P384", "ECC_NIST_P521",
 ], var.key_attributes.key_algorithm)
 error_message = "key_attributes.key_algorithm must be one of TDES_2KEY, TDES_3KEY, AES_128, AES_192, AES_256, HMAC_SHA224, HMAC_SHA256, HMAC_SHA384, HMAC_SHA512, RSA_2048, RSA_3072, RSA_4096, ECC_NIST_P256, ECC_NIST_P384, ECC_NIST_P521."
 }

 validation {
 condition = contains(["SYMMETRIC_KEY", "PRIVATE_KEY", "PUBLIC_KEY"], var.key_attributes.key_class)
 error_message = "key_attributes.key_class must be one of SYMMETRIC_KEY, PRIVATE_KEY, or PUBLIC_KEY."
 }

 validation {
 condition = contains([
 "TR31_B0_BASE_DERIVATION_KEY",
 "TR31_C0_CARD_VERIFICATION_KEY",
 "TR31_D0_SYMMETRIC_DATA_ENCRYPTION_KEY",
 "TR31_D1_ASYMMETRIC_KEY_FOR_DATA_ENCRYPTION",
 "TR31_E0_EMV_MKEY_APP_CRYPTOGRAMS",
 "TR31_E1_EMV_MKEY_CONFIDENTIALITY",
 "TR31_E2_EMV_MKEY_INTEGRITY",
 "TR31_E4_EMV_MKEY_DYNAMIC_NUMBERS",
 "TR31_E5_EMV_MKEY_CARD_PERSONALIZATION",
 "TR31_E6_EMV_MKEY_OTHER",
 "TR31_K0_KEY_ENCRYPTION_KEY",
 "TR31_K1_KEY_BLOCK_PROTECTION_KEY",
 "TR31_K2_TR34_ASYMMETRIC_KEY",
 "TR31_K3_ASYMMETRIC_KEY_FOR_KEY_AGREEMENT",
 "TR31_M1_ISO_9797_1_MAC_KEY",
 "TR31_M3_ISO_9797_3_MAC_KEY",
 "TR31_M6_ISO_9797_5_CMAC_KEY",
 "TR31_M7_HMAC_KEY",
 "TR31_P0_PIN_ENCRYPTION_KEY",
 "TR31_S0_ASYMMETRIC_KEY_FOR_DIGITAL_SIGNATURE",
 "TR31_V1_IBM3624_PIN_VERIFICATION_KEY",
 "TR31_V2_VISA_PIN_VERIFICATION_KEY",
 ], var.key_attributes.key_usage)
 error_message = "key_attributes.key_usage must be a valid TR-31 key usage value (e.g. TR31_P0_PIN_ENCRYPTION_KEY, TR31_C0_CARD_VERIFICATION_KEY, TR31_M7_HMAC_KEY) — see the AWS Payment Cryptography key-attributes reference."
 }
}

###############################################################################
# Secure-by-default posture
###############################################################################

variable "exportable" {
 description = <<EOT
Whether the key is exportable from the AWS Payment Cryptography service.
REQUIRED. FORCE-NEW. Defaults are NOT applied by this variable — the caller
must decide deliberately, but the recommended posture is false.

 - false (RECOMMENDED / secure default posture): the key's material never
 leaves the HSM boundary and can never be exported in any form — the
 non-exportable, HSM-bound posture appropriate for a regulated FI handling
 PCI-scoped payment key material. NEVER emitted in Terraform state either
 way, but false additionally blocks the ExportKey API entirely.
 - true (OPT-IN, loud warning): permits ExportKey (e.g. wrapped under a KEK
 for legacy HSM interop or partner key exchange via TR-34/TR-31/ECDH).
 Only enable this for a documented legacy-interop requirement — exporting
 payment key material, even wrapped, materially increases the blast
 radius of a compromised principal and should go through a security
 exception review before use.
EOT
 type = bool

 validation {
 condition = var.exportable == true || var.exportable == false
 error_message = "exportable must be a boolean (true or false)."
 }
}

variable "enabled" {
 description = "Whether the key is enabled for cryptographic operations. Defaults to true. Set false to disable the key without deleting it (data-plane operations against a disabled key fail)."
 type = bool
 default = true
}

variable "key_check_value_algorithm" {
 description = <<EOT
Algorithm AWS Payment Cryptography uses to calculate the key check value (KCV)
— a short, non-secret checksum used to confirm two parties hold the same key
without exposing key material. Null (default) lets the service pick the
algorithm conventional for the key type (ANSI_X9_24 for TDES keys, CMAC for
AES keys). Set explicitly only to match a counterparty's KCV convention.
EOT
 type = string
 default = null

 validation {
 condition = var.key_check_value_algorithm == null || contains(["ANSI_X9_24", "CMAC"], var.key_check_value_algorithm)
 error_message = "key_check_value_algorithm must be ANSI_X9_24, CMAC, or null to let the service choose."
 }
}

###############################################################################
# Aliases (child collection — for_each over a map)
###############################################################################

variable "aliases" {
 description = <<EOT
Friendly alias names pointing at this key, keyed by a stable logical name.
Each entry is one aws_paymentcryptography_key_alias bound to this module's key
via key_arn — all aliases in this map point at the SAME key (this module does
not manage aliases for other keys). Values may be given with or without the
"alias/" prefix (the module normalizes it, matching the AWS Payment
Cryptography convention alias/<name>). Defaults to an empty map — a key with
no alias is valid and referenced by ARN.

 aliases = {
 pin_translate = "alias/pin-translation-prod"
 legacy = "cvv-key" # normalized to "alias/cvv-key"
 }
EOT
 type = map(string)
 default = {}
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to the key created by this module. These merge with
provider-level default_tags; resource tags win on key conflict. The computed
tags_all output reflects the merged set. Key aliases are not taggable.
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = <<EOT
Optional Terraform operation timeouts for the key. All default to 30 minutes
(the AWS provider default) when left null — HSM-backed key generation and
scheduled deletion can take longer than typical control-plane calls.
EOT
 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = {}
}
