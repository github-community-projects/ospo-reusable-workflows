# Auto-labeler Reusable Workflow

> [!TIP]
> Pin the `uses:` line to a full commit SHA with a trailing version comment. See [Pinning to a SHA](../README.md#pinning-to-a-sha).

## Triggering

Call the workflow on `pull_request` and skip pull requests from forks. Avoid `pull_request_target`. GitHub blocks it on public repositories unless an organization Actions policy allows it, and a blocked run ends in `startup_failure` without starting a job. It also runs fork pull requests with a write token and the repository's secrets. This workflow never runs pull request code, so it does not expose them, but a step added later that does would. OSPS Baseline scanners flag the trigger under OSPS-BR-01.03.

```yaml
on:
  pull_request:
    types: [opened, reopened, edited, synchronize]
jobs:
  auto_labeler:
    # Fork pull requests get a read-only token and cannot be labeled.
    if: github.event.pull_request.head.repo.full_name == github.repository
    permissions:
      contents: read
      pull-requests: write
      issues: write
    uses: github-community-projects/ospo-reusable-workflows/.github/workflows/auto-labeler.yaml@[latest SHA here] # vX.Y.Z
    with:
      config-name: release-drafter.yml
    secrets:
      github-token: ${{ secrets.GITHUB_TOKEN }}
```

Label pull requests from forks by hand before merging, or use the two-stage workflows in [Labeling pull requests from forks](#labeling-pull-requests-from-forks). In a project where most pull requests come from forks, skipping forks skips most pull requests. The [release workflows](release.md) read labels when the pull request merges, so a label added by hand drives release notes and version bumps the same way.

If an organization Actions policy restricts the events this workflow can run on, add `pull_request` to its allowed events before you switch from `pull_request_target`. See [Migrating from `pull_request_target`](release.md#migrating-from-pull_request_target).

## Labeling pull requests from forks

Two workflows label every pull request, forks included, without `pull_request_target`:

- `auto-labeler-fork-plan.yaml` runs on `pull_request` with a read-only token. It computes the labels and uploads them as an artifact. It applies nothing.
- `auto-labeler-fork-apply.yaml` runs from a `workflow_run` trigger on the plan workflow. That run uses the default branch's workflow file and gets a write token, and it applies the labels.

On a fork pull request, the plan run uses the fork's copy of the calling workflow, so its artifact can say anything. The apply workflow trusts it only for label names:

- It finds the pull request from the plan run's head commit, repository and branch, and applies nothing unless exactly one open pull request matches.
- It applies only labels the default branch's autolabeler config can produce.
- It never applies a label listed in `deny-labels`, which defaults to `release`. A fork can therefore never add the label that cuts a release on merge. List every label that triggers a release, for example `release,breaking,feature,vuln` when you do not use `release-only-with-label`.
- It only adds labels. It never removes one.

The worst a forged plan can do is add a wrong label the config allows, such as `feature` on a fix. Check labels before merging.

Use both callers in place of the `pull_request` caller above, not alongside it. Name the plan workflow exactly as the apply workflow's `workflows:` list names it.

```yaml
# .github/workflows/auto-labeler-plan.yml
name: "Auto Labeler Plan"
on:
  pull_request:
    types: [opened, reopened, edited, synchronize]
permissions: {}
jobs:
  plan:
    permissions:
      contents: read
      pull-requests: read
      issues: read
    uses: github-community-projects/ospo-reusable-workflows/.github/workflows/auto-labeler-fork-plan.yaml@[latest SHA here] # vX.Y.Z
    with:
      config-name: release-drafter.yml
    secrets:
      github-token: ${{ secrets.GITHUB_TOKEN }}
```

```yaml
# .github/workflows/auto-labeler-apply.yml
name: "Auto Labeler Apply"
on:
  workflow_run: # zizmor: ignore[dangerous-triggers] no checkout; the plan is checked as label names only
    workflows: ["Auto Labeler Plan"]
    types: [completed]
permissions: {}
jobs:
  apply:
    permissions:
      actions: read
      contents: read
      pull-requests: write
      issues: write
    uses: github-community-projects/ospo-reusable-workflows/.github/workflows/auto-labeler-fork-apply.yaml@[latest SHA here] # vX.Y.Z
    with:
      config-name: release-drafter.yml
      deny-labels: release
    secrets:
      github-token: ${{ secrets.GITHUB_TOKEN }}
```

zizmor reports every `workflow_run` trigger as `dangerous-triggers`, because such a run gets a write token for code it did not write. The apply workflow never checks out or runs code from the pull request, so the example ignores the finding on that line. Keep the comment so the reason stays next to the trigger.

`workflow_run` starts only from the workflow file on the default branch, so the apply workflow does nothing until it merges. If an organization Actions policy restricts events, allow `pull_request` for the plan workflow and `workflow_run` for the apply workflow.

### Fork workflow inputs

`auto-labeler-fork-plan.yaml`:

- `config-name` (required): the autolabeler config file in `.github/`, for example `release-drafter.yml`.
- Secret `github-token` (required): a token that can read the repository and its pull requests. `GITHUB_TOKEN` works.
- Permissions: `contents: read`, `pull-requests: read`, `issues: read`.

`auto-labeler-fork-apply.yaml`:

- `config-name` (required): the same config file. The workflow reads it from the default branch, never from the pull request.
- `deny-labels` (optional, default `release`): comma-separated labels the workflow never applies, matched case-insensitively. Add every label that releases on merge. Set it to an empty string only if no label triggers anything.
- Secret `github-token` (required): a token that can label pull requests. `GITHUB_TOKEN` works.
- Permissions: `actions: read` to download the plan, `contents: read`, `pull-requests: write`, `issues: write`.

Neither workflow has outputs.

## Inputs

```yaml
- uses: github-community-projects/ospo-reusable-workflows/.github/workflows/auto-labeler.yaml@[latest SHA here] # vX.Y.Z
  permissions:
    contents: read # Read the autolabeler config
    pull-requests: write # Apply labels to the pull request
    issues: write # Auto-create labels missing from the repository
  with:
    # The name of the configuration file to use, default is release-drafter.yml
    # from the release-drafter/release-drafter GitHub Action
    config-name: release-drafter.yml
  secrets:
    # The GitHub token to use
    github-token: ${{ secrets.GITHUB_TOKEN }}
```

## Outputs

None

## Missing labels

If the autolabeler config references a label that does not exist in the repository, GitHub creates it automatically while applying it. This is why the workflow requires `issues: write`; the labels API is part of the Issues API.

Auto-created labels get a default color and no description. If you care about label colors or descriptions, pre-create the labels (for example with the [Labeler workflow](labeler.md)) and the auto-labeler will use them as-is.

> [!IMPORTANT]
> `issues: write` became required in v2.0.0. Callers referencing `@main` receive this change as soon as it merges and must add the grant to their permissions block immediately. Callers pinned to v1 must add it when they upgrade to v2. Without the grant the workflow fails at startup with "The nested job 'main' is requesting 'issues: write', but is only allowed 'issues: none'".
