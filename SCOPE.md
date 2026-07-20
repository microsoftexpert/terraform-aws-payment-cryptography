# terraform-aws-payment-cryptography — SCOPE

Composite module for an **AWS Payment Cryptography** Control Plane key — an
HSM-backed cryptographic key purpose-built for card and payment cryptography
workflows (PIN translation/verification, card verification values, TR-31/TR-34
key exchange, EMV master-key derivation, MAC generation/verification). It owns
the key and its friendly alias(es) so a single module call produces a
correctly-scoped, non-exportable-by-default payment key aligned with the Casey's
(NPI / PCI / GLBA / FCA) baseline.

- **Module type:** Composite (small)
- **Primary resource (keystone):** `aws_paymentcryptography_key.this`

> ⚠️ **This is a different AWS service from `aws_kms_key` / `terraform-aws-kms`.**
> AWS Payment Cryptography is a distinct, purpose-built service for PCI-scoped
> payment cryptographic workflows (PIN block translation, card verification
> value generation/verification, TR-31/TR-34/ECDH key exchange, EMV
> master-key derivation, ISO 9797 / CMAC / HMAC MAC operations) — it is not a
> general-purpose encryption key and is not interchangeable with a KMS CMK.
> Use `terraform-aws-kms` for general at-rest encryption (S3, RDS, EBS, etc.);
> use this module only for payment/card cryptographic key material.

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_paymentcryptography_key` — keystone (the HSM-backed payment key)
- `aws_paymentcryptography_key_alias` — friendly `alias/<name>` pointer(s), `for_each` over `var.aliases`

## Out-of-scope resources (consumed by reference, or not represented at all)

- **Card/PAN data, cryptogram data, or any cardholder data** — this module manages
  **key metadata only** (algorithm, class, usage, modes-of-use, state, KCV). It
  never touches, stores, or processes card numbers, PINs, or transaction data.
  Data-plane cryptographic operations (`Encrypt`/`Decrypt`/`GenerateCardData`/
  `TranslatePinData`/etc.) are AWS Payment Cryptography **Data Plane** API calls
  made by application code at runtime — entirely outside Terraform's scope.
- **Key material itself.** For `exportable = false` keys (the recommended,
  secure-by-default posture), the key material is generated inside and never
  leaves the HSM boundary — there is no API to read it back, and it **never
  appears in Terraform state** in any form. Even for `exportable = true` keys,
  Terraform never reads back or stores key material; export is a separate,
  explicit Data Plane `ExportKey` call outside this module.
- **IAM principals** referenced in the caller's IAM policies that grant access
  to this key's ARN — by `arn`, not created here.
- **The Multi-Party Approval (MPA) approval team**, if used for dual-control
  key operations — an account-level AWS Payment Cryptography construct
  configured outside Terraform (shared via AWS RAM).

## Consumes

| Input | Type | Source module |
|---|---|---|
| *(none)* | — | — |

> **Foundation-adjacent module** — this module consumes nothing from other
> infrastructure modules. It is typically wired standalone or alongside
> `terraform-aws-iam-role`/`terraform-aws-iam-policy` (which reference this key's
> `arn` in policy `Resource` elements — those policies are authored by the
> caller, not generated here).

## Required IAM permissions

Least-privilege actions the Terraform identity needs (scope to the key ARN
where possible; `CreateKey` cannot be resource-scoped because the ARN does not
exist yet):

| Action | Required for |
|---|---|
| `payment-cryptography:CreateKey` | Key creation (cannot be resource-scoped — no ARN yet) |
| `payment-cryptography:GetKey`, `payment-cryptography:ListKeys` | Read-back / plan refresh |
| `payment-cryptography:StartKeyUsage`, `payment-cryptography:StopKeyUsage` | `enabled` lifecycle toggling |
| `payment-cryptography:DeleteKey`, `payment-cryptography:RestoreKey` | Destroy (deletion is scheduled with a recovery window, like KMS) |
| `payment-cryptography:TagResource`, `payment-cryptography:UntagResource`, `payment-cryptography:ListTagsForResource` | Tagging |
| `payment-cryptography:CreateAlias`, `payment-cryptography:DeleteAlias`, `payment-cryptography:UpdateAlias`, `payment-cryptography:GetAlias`, `payment-cryptography:ListAliases` | Alias lifecycle |
| `payment-cryptography:ExportKey` | **Only** if any key in the account is created with `exportable = true` and is later exported (a Data Plane operation, not performed by this module, but the identity performing it needs this action) |

No `iam:PassRole` required — this module does not create or assume any IAM
role. Access to the key at runtime is controlled entirely by IAM identity/
resource policies scoped to the key `arn`, authored by the caller.

## AWS Prerequisites

- **Different service from KMS.** AWS Payment Cryptography is its own control
  plane (`payment-cryptography:*`) and data plane
  (`payment-cryptography-data:*`) — enabling it requires no special account
  opt-in, but the caller must ensure the IAM principal is permitioned for the
  distinct `payment-cryptography` action namespace, not `kms:*`.
- **No service-linked role** is required for standard key management. A
  service-linked role is only relevant if Multi-Party Approval (MPA) or
  Multi-Region key replication features are used (both configured outside
  this module).
- **Region availability.** AWS Payment Cryptography is available only in a
  subset of AWS Regions — confirm the target Region supports the service
  before authoring a caller that assumes it (no `region` variable is exposed
  here; the module inherits the caller's provider Region per the standard
  Casey's region model).
- **HSM boundary / PCI context.** Keys are generated and stored inside
  PCI PTS HSM-listed hardware security modules. For `exportable = false` keys,
  key material can never leave that boundary via any API — this is the
  strongest secure-by-default posture available and is why it is this
  module's default.
- **Quotas:** control-plane request rate limits apply per account/Region
  (`CreateKey`, `GetKey`, alias operations) — see the AWS Payment Cryptography
  service quotas page. High-volume key issuance (e.g. per-merchant BDKs)
  should be modeled with `for_each` batches sized under the request-rate quota.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Key id (identical to `arn` for this resource) | AWS Payment Cryptography API references |
| `arn` | Key ARN (`arn:aws:payment-cryptography:<region>:<acct>:key/<key-id>`) — cross-resource reference type | IAM policy `Resource` elements, `aws_paymentcryptography_key_alias.key_arn`, Data Plane `KeyIdentifier` |
| `key_check_value` | KCV — non-secret checksum confirming key identity between parties | Counterparty key-exchange verification (documentation/runbooks, not Terraform) |
| `key_origin` | Source of key material (service-generated vs. imported) | Audit |
| `key_state` | Lifecycle state (e.g. `CREATE_COMPLETE`, `DELETE_PENDING`) | Operational monitoring |
| `alias_names` | Map of logical alias key → normalized `alias/<name>` | Application config referencing the key by friendly name |
| `tags_all` | All tags incl. provider `default_tags` | Governance / audit |

> **No key-material output exists, by design.** There is nothing to emit: for
> `exportable = false` keys the service has no read-back API for key bytes at
> all, and this module intentionally never wires up the separate, explicit
> `ExportKey` Data Plane call even for `exportable = true` keys — that remains
> a deliberate, audited, out-of-band action taken by application code, never
> a Terraform side effect.

## Provider gotchas

- **`exportable` is FORCE-NEW.** Changing it destroys and recreates the key —
  because whether a key was *ever* exportable is itself a security-relevant,
  immutable fact the service will not let you toggle after creation.
- **Every field under `key_attributes` is FORCE-NEW.** AWS Payment
  Cryptography has no UpdateKey API for `key_algorithm`, `key_class`,
  `key_usage`, or `key_modes_of_use` — any change recreates the key with a
  new ARN and new key material. Plan changes to these fields as a deliberate
  key-rotation event (new key, re-point aliases, retire the old key) rather
  than an in-place edit.
- **`key_check_value_algorithm` interacts with `key_algorithm`.** The
  service's conventional default (ANSI_X9_24 for TDES, CMAC for AES) is used
  when left `null`; setting it explicitly should match the counterparty's KCV
  convention or key exchange can appear mismatched even though the key itself
  is correct.
- **Deletion is scheduled, not immediate** (mirrors KMS behavior) — destroying
  the key schedules deletion; the key is recoverable via `RestoreKey` within
  the waiting window before it completes. Confirm the exact window and
  `RestoreKey` semantics against the live API before relying on it in a
  runbook — this module does not expose a `deletion_window` argument because
  the underlying resource schema does not surface one as a Terraform argument.
- **`id` and `arn` are the same value** for this resource (confirmed from the
  provider's import identity schema, which requires only `arn`) — both are
  emitted for the house `id` + `arn` convention, not because they differ.
- **Aliases are a separate resource with their own lifecycle.** Renaming a
  logical key in `var.aliases` replaces the alias resource (new `alias_name`),
  not the key; the key's ARN and material are unaffected.
- **`tags` vs `tags_all`.** `var.tags` flows only to `aws_paymentcryptography_key`
  — `aws_paymentcryptography_key_alias` is **not taggable** (the resource
  exports no additional attributes beyond its identity). `tags_all` is the
  computed merge of resource tags over provider `default_tags` (resource tags
  win on key conflict); `default_tags` is the caller's provider-block concern.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Key exportability | `exportable` has **no default** — the caller must decide explicitly; recommended value is `false` (non-exportable, HSM-bound) | `exportable = true`, with a documented legacy-interop exception |
| Key enablement | `enabled = true` | `enabled = false` (disable without deleting) |
| Key material exposure | No Terraform-managed export path exists at all — `ExportKey` is never wired into this module | n/a — by design, not configurable |
| Scope of cryptographic operations | `key_modes_of_use` defaults every flag to `false` — the caller must positively enumerate only the operations the key needs (least-privilege modes-of-use, matching the TR-31 valid-combination tables) | Setting `no_restrictions = true` removes this floor — discouraged; prefer explicit narrow modes |

## Design decisions

- **Small composite, two resources.** The key and its alias(es) are
  inseparable in practice (nearly every consumer looks the key up by alias),
  so one module call produces both rather than requiring the caller to wire
  a second resource by hand.
- **`exportable` has no baked-in default**, unlike most Casey's secure-by-default
  booleans (which default to the secure value). Payment key exportability is
  consequential enough, and the two postures different enough in blast radius
  (HSM-bound and never-exportable vs. explicitly wrapped-and-exported for
  legacy interop), that the module forces the caller to state their intent
  rather than silently inheriting a default either direction. The Casey's
  **recommended** value is `false`; this is enforced in review, not in code.
- **`aliases` as a plain `map(string)`, not `map(object(...))`.** The
  underlying resource has exactly two arguments (`alias_name`, `key_arn`), and
  `key_arn` is always this module's own key — there is no per-alias
  configuration surface worth a nested object, so a flat map keeps the
  variable simple without sacrificing the `for_each`-over-a-stable-key pattern.
- **No key-policy resource in scope.** Unlike `terraform-aws-kms`
  (`aws_kms_key_policy`), AWS Payment Cryptography has no analogous
  Terraform-managed resource-policy resource at the time of authoring — access
  control is expressed entirely through IAM identity/resource policies scoped
  to the key `arn`, which callers author themselves (out of scope here,
  consistent with the Out-of-scope section above).
