#!/usr/bin/env bash
# Payment Ledger Audit Report generator.
# Usage: ./scripts/generate_ledger.sh [target_dir]   (default: batches)

target_dir="${1:-batches}"
maintainer_id="231018585"
high_value_limit=750

# The target directory must exist and contain at least one CSV file.
if [[ ! -d "$target_dir" ]]; then
    echo "ERROR: directory '$target_dir' does not exist" >&2
    exit 1
fi
shopt -s nullglob
csv_files=("$target_dir"/*.csv)
shopt -u nullglob
if (( ${#csv_files[@]} == 0 )); then
    echo "ERROR: no .csv files found in '$target_dir'" >&2
    exit 1
fi

total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0
declare -A cat_tx cat_approved cat_issues

for filepath in "${csv_files[@]}"; do
    while IFS=, read -r tx_id category status amount; do
        [[ -z "$tx_id" ]] && continue    # skip blank lines

        (( total_tx += 1 ))
        (( cat_tx["$category"] += 1 ))
        (( cat_approved["$category"] += 0 ))
        (( cat_issues["$category"] += 0 ))

        if [[ "$status" == "APPROVED" ]]; then
            (( approved_volume += amount ))
            (( cat_approved["$category"] += amount ))
        elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
            (( total_issues += 1 ))
            (( cat_issues["$category"] += 1 ))
        fi

        if (( amount > high_value_limit )); then
            (( high_value_tx += 1 ))
        fi
    done < "$filepath"
done

echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $total_issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"
for category in "${!cat_tx[@]}"; do
    if (( cat_issues["$category"] > 0 )); then
        flag="[REVIEW]"
    else
        flag="[CLEAR]"
    fi
    echo "-$category: ${cat_tx[$category]} transactions (\$${cat_approved[$category]} approved, ${cat_issues[$category]} issues) $flag"
done | sort
