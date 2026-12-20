#!/usr/bin/env bats

SHA=0123456789abcdef0123456789abcdef01234567

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/../apply-fork-labels.sh"
  WORK="$(mktemp -d)"
  mkdir "$WORK/bin"
  # Stub gh: log the arguments, print GH_STDOUT_<n> for the nth call (what gh
  # prints after --jq), falling back to GH_STDOUT, and exit with GH_EXIT_<n>,
  # falling back to GH_EXIT.
  cat > "$WORK/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
n=$(wc -l < "$GH_LOG" | tr -d ' ')
out="GH_STDOUT_$n"
code="GH_EXIT_$n"
printf '%s' "${!out-${GH_STDOUT:-}}"
exit "${!code-${GH_EXIT:-0}}"
STUB
  chmod +x "$WORK/bin/gh"
  export PATH="$WORK/bin:$PATH"
  export GH_LOG="$WORK/gh.log"

  cat > "$WORK/config.yml" <<'YAML'
autolabeler:
  - label: feature
    title: ['/^feat/i']
  - label: Bug
    title: ['/^fix/i']
  - label: release
    files: ['skills/**']
  - label: documentation
    files: ['docs/**']
YAML
  export CONFIG_FILE="$WORK/config.yml"
  export PLAN_FILE="$WORK/plan.txt"
  export DENY_LABELS=release
  export RUN_EVENT=pull_request RUN_CONCLUSION=success
  export HEAD_SHA="$SHA" HEAD_REPO=fork-owner/repo HEAD_BRANCH=my-branch
  export GITHUB_REPOSITORY=owner/repo
  unset GH_STDOUT GH_EXIT
}

teardown() {
  rm -rf "$WORK"
}

@test "applies planned labels the config can produce" {
  printf 'feature\ndocumentation\n' > "$PLAN_FILE"
  GH_STDOUT_1=$'42\n' run "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Added to #42: feature documentation"* ]]
  grep -q 'repos/owner/repo/pulls -f state=open -f head=fork-owner:my-branch' "$GH_LOG"
  grep -q "head.sha == \"$SHA\" and .head.repo.full_name == \"fork-owner/repo\"" "$GH_LOG"
  grep -q 'POST repos/owner/repo/issues/42/labels -f labels\[\]=feature -f labels\[\]=documentation' "$GH_LOG"
}

@test "never applies a denied label" {
  printf 'release\nfeature\n' > "$PLAN_FILE"
  GH_STDOUT_1=$'42\n' run "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Skipping denied label 'release'"* ]]
  ! grep -q 'labels\[\]=release' "$GH_LOG"
  grep -q 'labels\[\]=feature' "$GH_LOG"
}

@test "deny list matches case-insensitively and ignores spaces" {
  printf 'RELEASE\nfeature\n' > "$PLAN_FILE"
  DENY_LABELS=' Release , other' GH_STDOUT_1=$'42\n' run "$SCRIPT"
  [ "$status" -eq 0 ]
  ! grep -qi 'labels\[\]=release' "$GH_LOG"
}

@test "an empty deny list allows every config label" {
  printf 'release\n' > "$PLAN_FILE"
  DENY_LABELS='' GH_STDOUT_1=$'42\n' run "$SCRIPT"
  [ "$status" -eq 0 ]
  grep -q 'labels\[\]=release' "$GH_LOG"
}

@test "drops labels the config cannot produce" {
  printf 'feature\nadmin-approved\n' > "$PLAN_FILE"
  GH_STDOUT_1=$'42\n' run "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Skipping 'admin-approved'"* ]]
  ! grep -q 'admin-approved' "$GH_LOG"
}

@test "applies the config's spelling and drops duplicates" {
  printf 'bug\nBUG\n  Bug  \n' > "$PLAN_FILE"
  GH_STDOUT_1=$'42\n' run "$SCRIPT"
  [ "$status" -eq 0 ]
  grep -q 'issues/42/labels -f labels\[\]=Bug --silent' "$GH_LOG"
}

@test "nothing allowed makes no API call" {
  printf 'forged\n\n' > "$PLAN_FILE"
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to apply"* ]]
  [ ! -e "$GH_LOG" ]
}

@test "reads at most 50 planned labels" {
  { for i in $(seq 1 50); do echo "forged-$i"; done; echo feature; } > "$PLAN_FILE"
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$GH_LOG" ]
}

@test "missing plan file is a no-op" {
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"No plan file"* ]]
  [ ! -e "$GH_LOG" ]
}

@test "skips when the plan run was not a pull_request run" {
  printf 'feature\n' > "$PLAN_FILE"
  RUN_EVENT=push run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$GH_LOG" ]
}

@test "skips when the plan run did not succeed" {
  printf 'feature\n' > "$PLAN_FILE"
  RUN_CONCLUSION=failure run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$GH_LOG" ]
}

@test "no matching pull request applies nothing" {
  printf 'feature\n' > "$PLAN_FILE"
  GH_STDOUT_1='' run "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Found 0 open pull requests"* ]]
  [ "$(wc -l < "$GH_LOG")" -eq 1 ]
}

@test "more than one matching pull request applies nothing" {
  printf 'feature\n' > "$PLAN_FILE"
  GH_STDOUT_1=$'42\n43\n' run "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Found 2 open pull requests"* ]]
  [ "$(wc -l < "$GH_LOG")" -eq 1 ]
}

@test "rejects a malformed head SHA" {
  printf 'feature\n' > "$PLAN_FILE"
  HEAD_SHA='abc" or true' run "$SCRIPT"
  [ "$status" -eq 1 ]
  [ ! -e "$GH_LOG" ]
}

@test "rejects a malformed head repository" {
  printf 'feature\n' > "$PLAN_FILE"
  HEAD_REPO='owner/repo") | .number, ("x' run "$SCRIPT"
  [ "$status" -eq 1 ]
  [ ! -e "$GH_LOG" ]
}

@test "fails when the pull request lookup fails" {
  printf 'feature\n' > "$PLAN_FILE"
  GH_EXIT_1=1 run "$SCRIPT"
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not list pull requests"* ]]
}

@test "fails when adding labels fails" {
  printf 'feature\n' > "$PLAN_FILE"
  GH_STDOUT_1=$'42\n' GH_EXIT_2=1 run "$SCRIPT"
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not add labels to #42"* ]]
}
