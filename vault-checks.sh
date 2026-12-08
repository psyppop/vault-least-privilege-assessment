#!/usr/bin/env bash
set -euo pipefail

export VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"

read -r -s -p "Enter root token: " VAULT_TOKEN
echo
export VAULT_TOKEN

echo "Checking KV v2 mount..."
vault secrets list -detailed | grep -A2 '^secret/'

echo "Installing corrected policy..."
vault policy write demo-a-reader demo-a-reader.hcl

echo "Creating restricted token. Keep its output private."
vault token create -policy=demo-a-reader -no-default-policy

echo
echo "Before root setup, both secrets must be absent."
for name in demo-a demo-b; do
    output=$(vault kv get -mount=secret "$name" 2>&1 || true)
    if ! echo "$output" | grep -qi "No value found"; then
        echo "ERROR: $name was not confirmed absent."
        exit 1
    fi
    echo "PASS: $name is absent."
done

read -r -s -p "Enter the restricted token: " VAULT_TOKEN
echo
export VAULT_TOKEN

expect_denied() {
    local description="$1"
    shift

    local output
    if output=$("$@" 2>&1); then
        echo "FAIL: $description unexpectedly succeeded."
        return 1
    elif echo "$output" | grep -qiE 'permission denied|code: 403'; then
        echo "PASS: $description denied (403)."
    else
        echo "ERROR: $description failed for an unexpected reason:"
        echo "$output"
        return 1
    fi
}

echo "Testing creation denial..."
expect_denied "Create demo-a" vault kv put -mount=secret demo-a value=dummy
expect_denied "Create demo-b" vault kv put -mount=secret demo-b value=dummy

read -r -s -p "Enter root token for test-object setup: " VAULT_TOKEN
echo
export VAULT_TOKEN

echo "Creating dummy secrets and ACL test policy..."
vault kv put -mount=secret demo-a value=dummy
vault kv put -mount=secret demo-b value=dummy
vault policy write assessment-existing assessment-existing.hcl

read -r -s -p "Enter restricted token for final checks: " VAULT_TOKEN
echo
export VAULT_TOKEN

echo "Testing permitted read..."
output=$(vault kv get -mount=secret demo-a)
echo "$output" | grep -q dummy
echo "PASS: Read demo-a."

echo "Testing denied secret operations..."
expect_denied "Read demo-b" vault kv get -mount=secret demo-b
expect_denied "Update demo-a" vault kv put -mount=secret demo-a value=replacement
expect_denied "Update demo-b" vault kv put -mount=secret demo-b value=replacement

echo "Testing denied ACL administration..."
expect_denied "List ACL policies" vault policy list
expect_denied "Read existing ACL policy" vault policy read assessment-existing
expect_denied "Create ACL policy" vault policy write assessment-new assessment-existing.hcl
expect_denied "Update existing ACL policy" vault policy write assessment-existing assessment-existing.hcl
expect_denied "Delete existing ACL policy" vault policy delete assessment-existing

echo
echo "ALL PERMISSION CHECKS PASSED."
