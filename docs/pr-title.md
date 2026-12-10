# PR Title Reusable Workflow

> [!TIP]
> Pin the `uses:` line to a full commit SHA with a trailing version comment. See [Pinning to a SHA](../README.md#pinning-to-a-sha).

## Triggering

Call the workflow on `pull_request`. It only reads the pull request title, so the read-only token that fork pull requests get is enough. Avoid `pull_request_target`. GitHub blocks it on public repositories unless an organization Actions policy allows it, and a blocked run ends in `startup_failure` without starting a job. It also runs fork pull requests with a write token and the repository's secrets. This workflow never runs pull request code, so it does not expose them, but a step added later that does would. OSPS Baseline scanners flag the trigger under OSPS-BR-01.03.

```yaml
on:
  pull_request:
    types: [opened, reopened, edited, synchronize]
```

If an organization Actions policy restricts the events this workflow can run on, add `pull_request` to its allowed events before you switch from `pull_request_target`. See [Migrating from `pull_request_target`](release.md#migrating-from-pull_request_target).

## Inputs

```yaml
- uses: github-community-projects/ospo-reusable-workflows/.github/workflows/pr-title.yaml@[latest SHA here] # vX.Y.Z
  permissions:
    contents: read
    pull-requests: read
    statuses: write
  with:
    # Configure which types are allowed (newline-delimited).
    # From: https://github.com/commitizen/conventional-commit-types/blob/master/index.json
    # listing all below
    types: |
      build
      chore
      ci
      docs
      feat
      fix
      perf
      refactor
      revert
      style
      test
    scopes: |
      ci
      docs
    requireScope: true
  secrets:
    # The GitHub token to use
    github-token: ${{ secrets.GITHUB_TOKEN }}
```

## Outputs

None
