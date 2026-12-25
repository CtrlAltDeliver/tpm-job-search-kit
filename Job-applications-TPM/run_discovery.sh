#!/usr/bin/env bash
# Runs the ATS discovery pass for /apply and saves the candidates as JSON.
cd "$(dirname "$0")" || exit 1
python3 discover.py --seen seen.json --opps "TPM opportunities.xlsx" \
  > apply_candidates.json 2> apply_discovery.err || { cat apply_discovery.err >&2; exit 1; }
python3 -c 'import json; print(json.load(open("apply_candidates.json"))["stats"])'
