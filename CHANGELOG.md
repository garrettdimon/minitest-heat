## [Unreleased]

## [2.3.1] - 2026-12-27

Failures now point to your code when gems are installed inside the project, and Ruby 4.1 is officially supported.

### Added
- Ruby 4.1 is officially supported, along with 3.2 to 4.0.
- The README explains how to read `--heat-json` output when a failing Rails system test prints its screenshot path first.

### Fixed
- When gems are installed inside the project, such as in `.bundle`, the heat map, JSON and crash output point to your code.

## [2.3.0] - 2026-12-27

Crash output now starts with your code instead of the full backtrace, and failures are reported more completely in Rails, spec files and runs that end early.

### Added
- Each run prints its seed, such as `--seed=12345`, and JSON includes it as `seed`.
- In Rails, each error, failure and skip shows the command to rerun it, such as `bin/rails test test/models/order_test.rb:12`.
- `--verbose` prints each test's name and time, and whole exception messages.
- JSON issues list a test's other failures in `additional_failures`.

### Changed
- A crash lists your lines first, with `◂` on the one nearest the crash. Gems between them share one line. `--verbose`, or `--backtrace` in Rails, shows every line.

  ```text
  JSON::ParserError: unexpected character: 'oops}' at line 1 column 11
    json: common.rb:302 in JSON::Ext::Parser.parse
    app/order.rb:5 in Order.import ➜ `new(JSON.parse(text))` ◂
    app/checkout.rb:3 in Checkout.start ➜ `Order.import(text).total`
  ```

- The heat map in text output ranks files by errors and failures. Skipped and slow tests count only when nothing failed.
- A crash in a spec file's own code, or in a Ruby method called directly from a test, counts as `broken` instead of `errors`. Scripts that read the JSON should count both.
- On Minitest 6, Rails failures print once, in the report at the end, instead of also printing as they happen.

### Fixed
- A test that fails more than once, such as in an assertion and then in `teardown`, shows every failure.
- `--fail-fast` works in Rails, and its report includes the failure that stopped the run.
- When a run ends early, such as when a test calls `exit` or CI stops the job, Heat reports the tests that ran and the run fails. Some of these runs used to pass.
- JSON says `failed` for an interrupted run instead of `passed`.
- Failures show the right file and line after a test changes folders, and in `*_spec.rb` files.

### Removed
- `Backtrace::LineCount`, and `backtrace=`, `backtrace_locations`, `line_count` and `locations=` on `Output::Backtrace`. This only affects code that calls Heat's classes directly.

## [2.2.1] - 2026-09-24

### Fixed
- Display failures normally when a relevant source line contains non-ASCII text under a non-UTF-8 locale (such as `LC_ALL=C` or an unrecognized `LC_ALL`), or contains bytes that aren't valid UTF-8, instead of reporting that Heat couldn't display the failure. Source files are read as UTF-8 and invalid bytes are replaced, so a file that declares a non-UTF-8 encoding shows `�` for characters that aren't valid UTF-8.
- Under a non-UTF-8 locale, report failures whose messages include non-ASCII text read at runtime (such as command output or file contents) instead of losing them, and keep `--heat-json` output valid when they occur.
- Under a non-UTF-8 locale, report every failure in a project whose path contains non-ASCII characters, including errors that Minitest's own reporter can't display in that situation.

## [2.2.0] - 2026-09-16

### Added
- Support Minitest 6 with explicit plugin activation (`Minitest.load :heat`) and compatible test filtering, while retaining automatic discovery on Minitest 5.

### Changed
- Require Minitest `>= 5.22.3, < 7` and test both major versions in CI. Applications using older Minitest versions must upgrade Minitest before upgrading Heat.

### Fixed
- Install only one Heat reporter when the plugin is loaded repeatedly, preserving valid JSON output.
- Normalize relative result paths so test exceptions retain their classification and failure locations when invoked with relative filenames.
- Return an unsuccessful exit status when Heat cannot record a result, and keep JSON output valid by sending reporter diagnostics to stderr.
- Return an unsuccessful exit status when an explicit test filter matches no tests, consistent with Minitest; unfiltered empty runs remain successful.
- Preserve namespaced method names and handle current Ruby quoting in backtrace details.
- Tests classified as broken now cause an unsuccessful process exit instead of incorrectly reporting success to test runners and CI.
- JSON output explicitly loads the time library so timestamp formatting works on Ruby 3.2 and 3.3 without relying on another dependency to load it.
- Updated locked development dependencies for security advisories affecting concurrent-ruby, erb, and json.

## [2.1.1] - 2026-02-01

### Changed
- Converted ~90 single-expression methods to Ruby 3.0+ endless method syntax
- Moved dev dependencies from gemspec to Gemfile; changed `add_runtime_dependency` to `add_dependency`
- Moved constants above `private` in Output::Token for conventional ordering
- Replaced inline rubocop disables with targeted reek annotations
- Switched to leading-dot method chains, symbol-to-proc where applicable, and minor style fixes
- Removed unnecessary `begin`/`end` block in Output#print_tokens rescue
- Cleaned up test suite: removed redundant tests, fixed silent-pass conditionals, replaced fragile mutation-based setup with fresh instances, added ensure-based cleanup for filesystem tests

## [2.1.0] - 2026-01-30

### Added
- `inherently_slow_paths` configuration option to exclude directories (e.g. `test/system`, `test/integration`) from slow test reporting. Tests in listed paths still run and report errors and failures — they just aren't flagged as slow or painfully slow. ([#5](https://github.com/garrettdimon/minitest-heat/issues/5))

## [2.0.0] - 2026-01-29

### Breaking
- Require Ruby >= 3.2 (dropped 3.1 support)

### Fixed
- Contrived slow tests called nonexistent class methods, misclassifying as broken instead of slow/painful
- ConfigurationTest reset global thresholds without restoring, causing test-order-dependent JSON output inconsistencies
- Raised test slow thresholds to eliminate false positive slow warnings on normal tests
- Updated bundler from 2.6.9 to 2.7.2 to fix constant redefinition warnings with Ruby 3.4

## [1.3.0] - 2026-01-29

### Added
- JSON output mode via `--heat-json` flag for CI and tooling integration
- Expanded README documentation covering issue priority order and heat map scanning
- GitHub Actions release automation with trusted publishing to RubyGems
- Pre-release validation rake tasks (`release:preflight`, `release:check`, `release:audit`, `release:dry_run`)
- Comprehensive release documentation (RELEASING.md)

### Fixed
- Muted text now readable on light terminal backgrounds (uses terminal default color instead of gray)
- Defensive error handling throughout to prevent exception messages from bubbling up
- Off-by-one error in backtrace line_count calculation
- Handle nil values safely in source.rb, line_parser.rb, backtrace.rb, issue.rb, and output classes
- Bare rescue clause in output.rb now catches specific exceptions

### Changed
- Significantly improved test coverage for Output classes and Results
- Updated CI to test on Ruby 3.1, 3.2, 3.3, 3.4, and 4.0 on Ubuntu
- Made development dependencies (debug, awesome_print) optional for easier setup
- Removed deprecated codecov gem reference
- Removed outdated Travis CI configuration (GitHub Actions is now the primary CI)
- Updated GitHub Actions to use checkout@v4
- Updated Gemfile.lock so CI uses the latest patched dependency versions

## [1.2.0] - 2022-10-31

Mainly some improvements to make test failures more resilient and improve the formatting when there are issues.

- Don't consider binstubs project files when colorizing the stacktrace.
- Switch debugging from Pry to debug
- Ensure overly-long exception messages are truncated to reduce excessive scrolling
- Make backtrace display smarter about how many lines to display
- Fix bug that was incorrectly deleting the bin directory
- Prepare for better handling of "stack level too deep" traces

## [1.1.0] - 2021-12-09

The biggest update is that the slow thresholds are now configurable.

- Configurable Thresholds
- Fixed a bug where `vendor/bundle` gem files were considered project source code files
- Set up [GitHub Actions](https://github.com/garrettdimon/minitest-heat/actions) to ensure tests are run on Ubuntu latest and macOs for the [latest Ruby versions](https://github.com/garrettdimon/minitest-heat/blob/main/.github/workflows/main.yml)
- Fixed some tests that were accidentally left path-dependent and couldn't pass on other machines

## [1.0.0] - 2021-12-01

Initial release.
