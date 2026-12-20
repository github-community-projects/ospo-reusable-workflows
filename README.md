# Reusable Workflows

> [!IMPORTANT]
> The Release Image workflow is deprecated (consolidated into the Release workflow). The release workflow now comes in multiple variants so callers only grant the permissions they need — see [Choosing a variant](docs/release.md#choosing-a-variant).

This is a placeholder repo for multiple GitHub Actions we use in open source projects.

## Reusable Workflows Available

- [Auto-Labeler](docs/auto-labeler.md) (with a fork-safe variant)
- [Labeler](docs/labeler.md)
- [Major Version Updater](docs/major-version-updater.md)
- [PR Title](docs/pr-title.md)
- [Release](docs/release.md) (full, feature-flagged)
- [Release Minimal](docs/release-minimal.md)
- [Release GoReleaser](docs/release-goreleaser.md) (with and without attestation)
- [Release Container](docs/release-container.md) (with and without attestation)
- [Release Discussion](docs/release-discussion.md) (chainable announcement)

## Pinning to a SHA

Pin to a full commit SHA, never a tag or branch, and add the release version as a trailing comment. The examples in `docs/` show the format with a placeholder:

```yaml
uses: github-community-projects/ospo-reusable-workflows/.github/workflows/auto-labeler.yaml@[latest SHA here] # vX.Y.Z
```

Replace `[latest SHA here]` with the commit SHA of the latest release, and `vX.Y.Z` with that release's version. The placeholder is not a valid ref, so a copied example fails until you do.

Keep the `# vX.Y.Z` comment. It shows which release the SHA points to when someone reads the workflow file, and Dependabot updates it together with the SHA. A bare SHA still gets bumped, but the file no longer says which version it pins.

Find the SHA for a release on the [releases page](https://github.com/github-community-projects/ospo-reusable-workflows/releases). To verify that every pinned SHA has a matching version comment, run [pinact](https://github.com/suzuki-shunsuke/pinact) in check mode with comment verification (`pinact run --check --verify-comment`).

> [!CAUTION]
> Check the permissions in each reusable workflow to ensure the GitHub token you pass from your calling workflow meets the required permissions. Most of the time just passing `${{ secrets.GITHUB_TOKEN }}` is sufficient.
> This may require you to go to your repository settings and then Actions to `Actions Permission` and enable reusable workflows. You may also need to update `Workflow Permissions` to `Read and write permissions`.
>
> [Workflows](.github/workflows)

> [!TIP]
> In order to update the semver version of a release both the `release` and a semver label (`major`, `minor`, or `patch`) must be used on the pull request that is merged to `main`.
>
> This is to prevent accidental version bumps from pull requests that are not intended to be releases. (example: Dependabot PRs that label themselves with semver labels)
>
> To take the version from a file in your repository instead, set the `version-file` input. See [Version from a file](docs/release.md#version-from-a-file).

> [!TIP]
> You can reuse the following files in this repository in your own as they are used by the reusable workflows:
>
> - [labeler.yml](.github/labeler.yml)
> - [release-drafter.yaml](.github/release-drafter.yaml)

> [!NOTE]
> The container image generated in this repo is a placeholder, it contains the files of this repository to ensure it shows "change" and a new container image digest is generated. This allows us to see tagging of the new container image is working and newly generated attestation is related to a new SHA/digest in the [packages view](https://github.com/github-community-projects/ospo-reusable-workflows/pkgs/container/ospo-reusable-workflows).
