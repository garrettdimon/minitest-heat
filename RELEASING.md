# Releasing Minitest Heat

## Quick Reference

For example, to release 2.3.0:

1. Merge a pull request that sets the version to 2.3.0 and writes its changelog.
2. Run the final checks on `main`.
3. The owner says yes to that exact commit.
4. Tag it `v2.3.0` and push the tag. GitHub takes over from here.
5. The owner approves the release on GitHub, and the gem goes out.
6. Install the gem from RubyGems and try it.

## What GitHub Does

Pushing a version tag starts the release workflow. Nothing reaches RubyGems until every check
passes and the owner approves:

1. It checks that the tagged commit is on `main`, that the tag matches `version.rb`, and that
   `CHANGELOG.md` lists changes for that version.
2. It waits for the tests on that commit, and stops if they failed. Tests only run on the last
   commit of each merge, so that's the one to tag.
3. It pauses until the owner approves.
4. It publishes the gem to RubyGems.
5. It creates the GitHub Release from that version's part of the changelog.

## Release Steps

### 1. Prepare the Release

On a new branch, edit `lib/minitest/heat/version.rb`:

```ruby
VERSION = 'X.Y.Z'
```

Update `Gemfile.lock` to match. Only Heat's own version should change:

```bash
bundle lock --local
```

Move the changelog's `[Unreleased]` items to a section for the new version, dated the day you
publish. Write facts that help someone decide whether to upgrade: what's different when they use Heat,
and anything they need to change. Group small fixes, and leave out how each bug worked:

```markdown
## [Unreleased]

## [X.Y.Z] - YYYY-MM-DD

One sentence on what this version changes.

### Added
- What Heat does now.

### Changed
- What's different, and anything people need to do about it.

### Fixed
- What works now.
```

Commit the three files, open a pull request, and merge it once CI passes.

### 2. Check `main`

```bash
git switch main && git pull --ff-only
bundle exec rake release:preflight
bundle exec rake release:dry_run
git rev-parse HEAD
```

The owner approves that exact commit before anything is tagged. If `main` changes afterwards,
run the checks again and ask again.

### 3. Tag and Push

```bash
git tag vX.Y.Z COMMIT
git push origin vX.Y.Z
```

### 4. Approve the Release

Open the release in the [Actions tab](https://github.com/garrettdimon/minitest-heat/actions),
choose "Review deployments", and approve `rubygems`. Only the owner does this. A coding agent
never does it for them.

### 5. Verify

- Check [RubyGems](https://rubygems.org/gems/minitest-heat) for the new version
- Check [GitHub Releases](https://github.com/garrettdimon/minitest-heat/releases) for the release page
- Install the published gem into an empty folder, and run a small test file with it:

```bash
gem install minitest-heat -v X.Y.Z --install-dir "$(mktemp -d)"
```

## Versioning Policy

Follow [Semantic Versioning](https://semver.org/):

- **MAJOR** (x.0.0): Breaking changes to public API or configuration
- **MINOR** (0.x.0): New features, deprecations
- **PATCH** (0.0.x): Bug fixes, documentation

### What's a Breaking Change?

- Removing or renaming public classes/methods
- Changing method signatures incompatibly
- Changing default configuration behavior
- Dropping Ruby version support

## Local Tools

### Full Preflight Check

Run all checks on `main` before tagging:

```bash
bundle exec rake release:preflight
```

This runs tests, security audit, and release validation in sequence.

### Individual Tasks

| Task | Purpose |
|------|---------|
| `rake release:preflight` | Run all checks (test, audit, check) |
| `rake release:check` | Validate version format, changelog entry, git state |
| `rake release:audit` | Check for vulnerable dependencies |
| `rake release:dry_run` | Build gem locally, show contents and size |
| `rake test` | Run test suite |

### Preview a Release

Before tagging, preview what the gem will contain:

```bash
bundle exec rake release:dry_run
```

This builds the gem, displays its contents and size, then cleans up.

## One-Time Setup

### RubyGems Trusted Publishing

1. Go to [rubygems.org/profile/oidc/pending_trusted_publishers](https://rubygems.org/profile/oidc/pending_trusted_publishers)
2. Add trusted publisher:
   - **Gem name:** `minitest-heat`
   - **Repository owner:** `garrettdimon`
   - **Repository name:** `minitest-heat`
   - **Workflow filename:** `release.yml`
   - **Environment:** `rubygems`

### GitHub Environment

1. Go to repository Settings > Environments
2. Create environment named `rubygems`
3. Add the owner as a required reviewer, and turn off "Allow administrators to bypass"
4. Allow deployments only from `main` and version tags (`v*`)

### Repository Ruleset

1. Go to repository Settings > Rules > Rulesets
2. Edit the `main` ruleset (or create one targeting the default branch)
3. Enable "Require a pull request before merging"
4. Enable "Require status checks to pass" with these checks:
   - `Security`
   - `Test (Ruby 3.2)`
   - `Test (Ruby 3.3)`
   - `Test (Ruby 3.4)`
   - `Test (Ruby 4.0)`
   - `Test (Ruby 4.1)`
   - `Changelog`
   - `Version`

## Troubleshooting

When a release fails, first check
[RubyGems](https://rubygems.org/gems/minitest-heat/versions) for the version. What to do next
depends on whether people can already install it. Never force-push `main`.

### RubyGems Has the Version

People may have installed it, so keep the tag. Never move it, delete it or use it again.

- **The gem is good, but the GitHub Release is missing:** rerun only the failed "GitHub Release"
  job. If that can't work, create the release for the existing tag by hand, using that version's
  part of the changelog.
- **The gem itself is wrong:** prepare a new patch release.

### RubyGems Doesn't Have the Version

Nothing was published, so you can delete the tag and use it again:

```bash
git tag -d vX.Y.Z
git push origin :vX.Y.Z
```

- **"Release tags must point to a commit on the main branch":** tag the last commit of a merge to
  `main`.
- **"CI never ran on main" or "CI didn't pass":** tag the last commit of a merge to `main`. If CI
  failed for a reason unrelated to the code, rerun CI and then the release, and keep the tag.
- **The version or changelog doesn't match the tag:** fix it in a new pull request, then start
  again from step 2.
- **"You do not have permission to push to this gem":** the RubyGems trusted publisher isn't
  configured, or the environment's name doesn't match. Check the one-time setup above, then rerun
  the failed job. The tag can stay.

Don't publish from your own computer. That skips the CI check and the approval.
