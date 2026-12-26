## [Unreleased]

## [2.3.0] - 2026-12-26

When a test crashes, Heat now takes you to the line in your own code first. It also fixes many cases where Heat pointed to the wrong line, hid a failure or, now and then, got the result of the run wrong.

It works with the same Ruby and Minitest versions as 2.2.1. Most projects can update without changing anything.

### Before You Update

You only need this part if a script or CI job reads Heat's output, or your code calls Heat's classes.

**If you count `errors` in the JSON, count `broken` too.** `errors` means your app crashed. `broken` means the test itself did. Some crashes were in the wrong group, such as this one on Ruby 3.3 and 3.4, where the mistake is in the test:

```ruby
def test_reads_the_price
  price = Integer('12 dollars')
```

```text
2.2.1:  "errors": 1, "broken": 0
2.3.0:  "errors": 0, "broken": 1
```

The same goes for a mistake in a `*_spec.rb` file, a test method that calls itself forever, and a crash in a test's `teardown` after a failed assertion. The run fails either way.

**`failure_location` in the JSON can name a different line.** It's now always the line of yours closest to the problem. If a test fails twice, it's the more serious failure, and the other is in the new `additional_failures` list. The `heat_map` counts both.

**Crashes look different in the terminal.** If a script reads that text, for example to find full file paths, switch it to `--heat-json`.

**A few internal methods are gone.** They were never documented, and only drew the old crash output: the class `Minitest::Heat::Backtrace::LineCount`, and `line_count`, `backtrace_locations`, `backtrace=` and `locations=` on `Minitest::Heat::Output::Backtrace`. `Minitest::Heat::Issue.unexpected_error_message` now takes a second argument.

### Added

- **Repeat a run in the same order.** Heat prints the run's seed, such as `--seed=12345`. Pass it back when a test only fails in a certain order. It's in the JSON too.
- **Copy the command to rerun a test.** In Rails, each error, failure and skip shows one, such as `bin/rails test test/models/order_test.rb:12`.
- **See more with `--verbose`.** It prints each test's name and time as it runs, why a test was skipped, and the whole message of an exception.
- **Get every failure in the JSON.** `additional_failures` lists the others when one test fails more than once.

### Changed

- **Your code comes first when a test crashes.** Your files have short paths, `◂` marks the line closest to the crash, and the gems in between share one line, such as `via activerecord, activesupport`. Before, gems could fill all 20 lines and push yours out.

  ```text
  JSON::ParserError: unexpected character: 'oops}' at line 1 column 11
    json: common.rb:302 in JSON::Ext::Parser.parse
    app/order.rb:5 in Order.import ➜ `new(JSON.parse(text))` ◂
    app/checkout.rb:3 in Checkout.start ➜ `Order.import(text).total`
    test/checkout_test.rb:3 in CheckoutTest#test_starts_from_a_saved_cart ➜ `Checkout.start('{"items": oops}')`
  ```

  It shows up to eight of your lines, plus the test's. To see every line, use `--verbose`, or `--backtrace` in Rails.
- **Rails failures appear once, at the end of the run.** On Minitest 6, Rails also printed each one while the tests were still running.
- **The gem is smaller.** It no longer includes files only used to develop Heat.

### Fixed

#### Finding the Problem

- **A failing `teardown` no longer hides.** If an assertion failed and then `teardown` crashed, Heat called the test an error but showed only the assertion. Now you see both:

  ```text
  Broken Test · Total
  test/upload_test.rb:6 ➜ 3
    raise "couldn't delete the upload"
  RuntimeError: couldn't delete the upload
    test/upload_test.rb:3 in UploadTest#teardown ➜ `raise "couldn't delete the upload"` ◂

  Also Failure · test/upload_test.rb:7
    assert_equal 20, 15
  Expected: 20
    Actual: 15
  ```

- **Spec files point to the line that failed.** Failures in `*_spec.rb` files pointed to the `it` line.
- **Shared helpers no longer take the blame.** If `test_helper.rb` wraps every test, a crash now points to your code instead of the wrapper. When several tests crash on the same line of a shared `setup`, the heat map names each test.
- **Long messages say when they've been cut.** Heat shows the first line of an exception's message, and used to drop the rest without saying so.
- **A method that calls itself forever takes a line or two.** Heat shows it once with a count, such as `(repeats 10,902 times)`, instead of filling the screen with `(Unrecognized File)`.
- **Ruby's own methods have names.** A crash inside one shows `ruby: kernel:288 in Kernel#Integer` instead of `(Unrecognized File)`. Code run with `eval` shows its original line.
- **The heading names the file** when a failure is in a different test file from the test.
- **Similar folder names no longer get mixed up.** With your project in `app`, files in `app-client` beside it counted as yours.

#### The Heat Map

- **Failing files always come first.** Files with only skipped or very slow tests could take all five places, so the heat map left out failing files or came out empty.
- **Only the problems shown decide the order.** A file with one failure and several skips could rank above a file with three failures. Files that tie are now in alphabetical order, so the list stays the same from run to run.
- **It says when there's more,** such as `(2 more files with problems)`.

#### Right Results, Every Time

- **Pressing Ctrl-T no longer turns a failing run into a passing one.** On macOS and BSD, checking progress before the first failure made Heat report success.
- **`--fail-fast` works in Rails.** Depending on your setup, it was ignored, or the run stopped without showing the failure.
- **A run you stop partway says `failed` in the JSON.** It said `passed` if the tests that had finished passed.
- **Tests can change or delete the folder they're in.** That cost you line numbers, and could fail a run where every test passed.
- **A test that never finished is reported** when a parallel Rails process crashes.
- **Tests you've marked as slow on purpose stay out of the JSON's problem lists.** Files under `inherently_slow_paths` were still listed.
- **Unusual text no longer gets in the way.** Heat handles accented file paths on systems that aren't set to UTF-8, test names with invalid characters, and errors without line numbers.
- **Heat works with more plugins.** One that asked Heat where to print could stop the run before any test.
- **The changelog link on RubyGems works.**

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
