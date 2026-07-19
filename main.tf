###############################################################################
# Normalize alias names to the required "alias/" prefix
###############################################################################

locals {
 aliases = {
 for k, a in var.aliases:
 k => (startswith(a, "alias/") ? a: "alias/${a}")
 }
}

###############################################################################
# Payment Cryptography key (keystone)
#
# HSM-backed control-plane key. exportable and every field under
# key_attributes are FORCE-NEW — AWS Payment Cryptography has no UpdateKey
# API for algorithm/class/usage/modes-of-use, so changing any of them
# destroys and recreates the key (new ARN, new key material).
###############################################################################

resource "aws_paymentcryptography_key" "this" {
 exportable = var.exportable
 enabled = var.enabled

 key_check_value_algorithm = var.key_check_value_algorithm

 dynamic "key_attributes" {
 for_each = [var.key_attributes]
 content {
 key_algorithm = key_attributes.value.key_algorithm
 key_class = key_attributes.value.key_class
 key_usage = key_attributes.value.key_usage

 dynamic "key_modes_of_use" {
 for_each = [key_attributes.value.key_modes_of_use]
 content {
 decrypt = try(key_modes_of_use.value.decrypt, false)
 derive_key = try(key_modes_of_use.value.derive_key, false)
 encrypt = try(key_modes_of_use.value.encrypt, false)
 generate = try(key_modes_of_use.value.generate, false)
 no_restrictions = try(key_modes_of_use.value.no_restrictions, false)
 sign = try(key_modes_of_use.value.sign, false)
 unwrap = try(key_modes_of_use.value.unwrap, false)
 verify = try(key_modes_of_use.value.verify, false)
 wrap = try(key_modes_of_use.value.wrap, false)
 }
 }
 }
 }

 timeouts {
 create = try(var.timeouts.create, null)
 update = try(var.timeouts.update, null)
 delete = try(var.timeouts.delete, null)
 }

 tags = var.tags
}

###############################################################################
# Key aliases (optional, child collection) — all point at this module's key
###############################################################################

resource "aws_paymentcryptography_key_alias" "this" {
 for_each = local.aliases

 alias_name = each.value
 key_arn = aws_paymentcryptography_key.this.arn
}
