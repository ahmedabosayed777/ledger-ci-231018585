#!/usr/bin/env bash
# 5-phase CI Quality Gate for the Payment Ledger.
# Exit code 0 = all checks passed, 1 = at least one check failed.

failures=0

pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1" >&2; (( failures += 1 )); }

# Phase 1 - Structure
check_structure() {
    echo "=== Phase 1: Structure ==="
    local dir
    for dir in batches scripts tests/sample_batches; do
        if [[ -d "$dir" ]]; then
            pass "directory $dir exists"
        else
            fail "directory $dir is missing"
        fi
    done
    if [[ -f tests/expected_output.txt ]]; then
        pass "tests/expected_output.txt exists"
    else
        fail "tests/expected_output.txt is missing"
    fi
}

# Phase 2 - Script hygiene and syntax
check_scripts() {
    echo "=== Phase 2: Script Hygiene & Syntax ==="
    local script first_line
    for script in scripts/*.sh; do
        first_line=$(head -n 1 "$script")
        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            pass "$script has a valid shebang"
        else
            fail "$script has an invalid shebang: '$first_line'"
        fi
        if [[ -x "$script" ]]; then
            pass "$script is executable"
        else
            fail "$script is not executable (run chmod +x $script)"
        fi
        if bash -n "$script" 2>/dev/null; then
            pass "$script has no syntax errors"
        else
            fail "$script has syntax errors (bash -n)"
        fi
    done
}

# Phase 3 - Secret scan
check_secrets() {
    echo "=== Phase 3: Secret Scan ==="
    local matches
    matches=$(grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/)
    if [[ -n "$matches" ]]; then
        fail "possible secrets found:"
        echo "$matches" >&2
    else
        pass "no secrets found in batches/ and scripts/"
    fi
}

# Phase 4 - CSV schema validation
check_batches() {
    echo "=== Phase 4: CSV Schema Validation ==="
    local file line_no tx_id category status amount extra file_ok
    for file in batches/*.csv; do
        if [[ ! -s "$file" ]]; then
            fail "$file is empty"
            continue
        fi
        file_ok=1
        line_no=0
        while IFS=, read -r tx_id category status amount extra; do
            (( line_no += 1 ))
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                fail "$file line $line_no: must have exactly 4 columns with tx_id and category"
                file_ok=0
            fi
            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                fail "$file line $line_no: invalid status '$status'"
                file_ok=0
            fi
            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                fail "$file line $line_no: invalid amount '$amount'"
                file_ok=0
            fi
        done < "$file"
        if (( file_ok )); then
            pass "$file schema is valid ($line_no rows)"
        fi
    done
}

# Phase 5 - Automated functional test
check_functional_test() {
    echo "=== Phase 5: Automated Functional Test ==="
    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        pass "generate_ledger.sh output matches tests/expected_output.txt"
    else
        fail "generate_ledger.sh output does not match tests/expected_output.txt"
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo "======================================"
if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
