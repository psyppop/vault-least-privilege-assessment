# HashiCorp Vault Least-Privilege Policy Assessment

## 1. Objective

Restrict a deployment job so that it can read only the credentials
belonging to application demo-a.

The corrected policy is named `demo-a-reader`.

## 2. Environment

- Operating system: Windows
- Shell: Git Bash
- Vault version: v2.2.2
- Server: Local HashiCorp Vault development server
- Address: http://127.0.0.1:8200
- Storage: In-memory
- Secrets engine: KV version 2 mounted at secret/

The mount was verified using:

    vault secrets list -detailed

The output confirmed `secret/` as a KV engine with version 2.

## 3. Original policy and security issue

The inherited policy was:

    path "secret/data/*" {
      capabilities = ["read", "update"]
    }

This policy is too broad because the wildcard matches multiple
application secret paths, not just demo-a.

For existing secrets, it permits reading and updating their values.
For absent secrets, it does not grant the `create` capability.
It also does not grant deletion or listing.

The deployment job needs only read access to demo-a.

## 4. Corrected policy

The corrected policy is:

    path "secret/data/demo-a" {
      capabilities = ["read"]
    }

This grants only read access to the exact KV v2 data path
for demo-a.

It does not grant access to demo-b, write, update, delete,
create, or ACL policy administration.

The restricted token was created using:

    vault token create -policy=demo-a-reader -no-default-policy

Its assigned policies were verified locally to contain only
`demo-a-reader`. No default, root, or identity policies were assigned.

## 5. CLI path versus policy path

KV version 2 uses an underlying API path that differs from
the simplified path used by the KV CLI.

For example:

    vault kv get -mount=secret demo-a

uses the underlying data path:

    secret/data/demo-a

Therefore, the Vault policy must use `secret/data/demo-a`,
not `secret/demo-a`.

## 6. Verification procedure

The permission tests were performed using actual requests
with the restricted token.

### Before creating either secret

- Create demo-a: denied (403).
- Create demo-b: denied (403).

### After root setup created both dummy secrets

- Read demo-a: allowed.
- Read demo-b: denied (403).
- Update demo-a: denied (403).
- Update demo-b: denied (403).

### ACL policy administration

A disposable policy named `assessment-existing` was created
using the root token. `assessment-new` was left absent.

Using the restricted token:

- List ACL policies: denied (403).
- Read assessment-existing: denied (403).
- Create assessment-new: denied (403).
- Update assessment-existing: denied (403).
- Delete assessment-existing: denied (403).

The ACL write attempts used valid HCL.

The restricted token was used for all evaluated permission checks.
Root access was used only for environment preparation and test setup.

## 7. Redacted verification results

| Operation | Result |
|---|---|
| Read demo-a | ALLOWED |
| Create demo-a before setup | DENIED - 403 |
| Create demo-b before setup | DENIED - 403 |
| Read demo-b | DENIED - 403 |
| Update demo-a | DENIED - 403 |
| Update demo-b | DENIED - 403 |
| List ACL policies | DENIED - 403 |
| Read existing ACL policy | DENIED - 403 |
| Create new ACL policy | DENIED - 403 |
| Update existing ACL policy | DENIED - 403 |
| Delete existing ACL policy | DENIED - 403 |

No active Vault tokens or real credentials are included.

## 8. Reproduction

Start a fresh local development server:

    vault server -dev

In another terminal:

    export VAULT_ADDR="http://127.0.0.1:8200"

Run the permission-check script from this directory:

    bash vault-checks.sh

The script prompts for root and restricted tokens without
printing them and checks that unexpected successes or
non-authorization errors fail the test.

## 9. Limitations

Vault development mode stores data in memory. All policies,
tokens, and secrets are lost when the server stops.

This environment is disposable and is not suitable for production.
The assessment covers access-control decisions only, not
production deployment, TLS, audit devices, persistent storage,
or authentication-role design.
