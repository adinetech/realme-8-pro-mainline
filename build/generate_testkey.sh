#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

key="${1:-build/testkey_rsa2048.pem}"

if [[ -e "$key" ]]; then
    echo "Refusing to overwrite existing key: $key" >&2
    exit 1
fi

mkdir -p "$(dirname "$key")"
umask 077
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$key"
chmod 600 "$key"

echo "Generated test-only AVB signing key: $key"
