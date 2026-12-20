#!/usr/bin/env bash
# Apply the labels a pull_request run planned, from a trusted workflow_run run.
#
# Usage: apply-fork-labels.sh
#
# Inputs come from environment variables, which is how the auto-labeler-fork-apply
# workflow invokes the inline copy:
#   PLAN_FILE       Labels the plan run proposed, one per line. The plan run
#                   may come from a fork and run the fork's workflow file, so
#                   this file is untrusted: it only proposes label names.
#   CONFIG_FILE     The autolabeler config read from the default branch. Only
#                   labels its autolabeler section can produce are applied.
#   DENY_LABELS     Comma-separated labels never applied, even when the config
#                   can produce them. Matched case-insensitively.
#   RUN_EVENT       github.event.workflow_run.event of the plan run.
#   RUN_CONCLUSION  github.event.workflow_run.conclusion of the plan run.
#   HEAD_SHA        github.event.workflow_run.head_sha.
#   HEAD_REPO       github.event.workflow_run.head_repository.full_name.
#   HEAD_BRANCH     github.event.workflow_run.head_branch.
#   GITHUB_REPOSITORY, and a token in GH_TOKEN for gh.
#
# The pull request is found from the head SHA, repository and branch, never
# from the plan file, and must match exactly one open pull request. Labels are
# only added, never removed. Exits 0 when there is nothing to apply, and 1 when
# an input is malformed or a GitHub API call fails.
set -euo pipefail

max_labels=50

fail() {
  echo "::error::$*" >&2
  exit 1
}

if [ "${RUN_EVENT:-}" != "pull_request" ]; then
  echo "Plan run was triggered by '${RUN_EVENT:-}', not pull_request; nothing to apply"
  exit 0
fi
if [ "${RUN_CONCLUSION:-}" != "success" ]; then
  echo "Plan run concluded '${RUN_CONCLUSION:-}'; nothing to apply"
  exit 0
fi

[ -n "${GITHUB_REPOSITORY:-}" ] || fail "GITHUB_REPOSITORY is not set"
[[ "${HEAD_SHA:-}" =~ ^[0-9a-f]{40}$ ]] || fail "HEAD_SHA is not a commit SHA: '${HEAD_SHA:-}'"
[[ "${HEAD_REPO:-}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || fail "HEAD_REPO is not owner/name: '${HEAD_REPO:-}'"
[ -n "${HEAD_BRANCH:-}" ] || fail "HEAD_BRANCH is not set"
[ -f "${CONFIG_FILE:-}" ] || fail "CONFIG_FILE not found: '${CONFIG_FILE:-}'"

if [ ! -f "${PLAN_FILE:-}" ]; then
  echo "No plan file; nothing to apply"
  exit 0
fi

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

# Labels the trusted config can produce, keyed by lowercase name so a planned
# label is applied with the config's spelling.
declare -A allowed=()
while IFS= read -r label; do
  [ -n "$label" ] && allowed["$(lower "$label")"]="$label"
done < <(yq -r '.autolabeler[]?.label // ""' "$CONFIG_FILE")

declare -A denied=()
IFS=',' read -r -a deny_list <<< "${DENY_LABELS:-}"
for label in "${deny_list[@]}"; do
  label="${label#"${label%%[![:space:]]*}"}"
  label="${label%"${label##*[![:space:]]}"}"
  [ -n "$label" ] && denied["$(lower "$label")"]=1
done

declare -A seen=()
labels=()
while IFS= read -r label; do
  label="${label#"${label%%[![:space:]]*}"}"
  label="${label%"${label##*[![:space:]]}"}"
  [ -n "$label" ] || continue
  key=$(lower "$label")
  if [ -n "${denied[$key]:-}" ]; then
    echo "Skipping denied label '$label'"
    continue
  fi
  if [ -z "${allowed[$key]:-}" ]; then
    echo "Skipping '$label': the autolabeler config cannot produce it"
    continue
  fi
  [ -z "${seen[$key]:-}" ] || continue
  seen[$key]=1
  labels+=("${allowed[$key]}")
done < <(head -n "$max_labels" "$PLAN_FILE")

if [ "${#labels[@]}" -eq 0 ]; then
  echo "No planned label is allowed; nothing to apply"
  exit 0
fi

owner="${HEAD_REPO%%/*}"
if ! numbers=$(gh api -X GET "repos/$GITHUB_REPOSITORY/pulls" \
  -f state=open -f "head=$owner:$HEAD_BRANCH" -f per_page=100 \
  --jq ".[] | select(.head.sha == \"$HEAD_SHA\" and .head.repo.full_name == \"$HEAD_REPO\") | .number"); then
  fail "could not list pull requests for $owner:$HEAD_BRANCH"
fi

count=$(printf '%s' "$numbers" | grep -c . || true)
if [ "$count" -ne 1 ]; then
  echo "Found $count open pull requests for $HEAD_REPO at $HEAD_SHA; nothing to apply"
  exit 0
fi
number="$numbers"

args=()
for label in "${labels[@]}"; do
  args+=(-f "labels[]=$label")
done
gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$number/labels" "${args[@]}" --silent ||
  fail "could not add labels to #$number"

echo "Added to #$number: ${labels[*]}"
