## [Unreleased]

## [2.3.0] - 2026-12-26

### Upgrade Notes
This version still supports Ruby 3.2 and Minitest 5.22.3 or newer. Most projects can update without changing anything. Check these if something reads Heat's output or calls its classes:

- **Read both `errors` and `broken` in JSON's `statistics`.** Some crashes in a test's own code moved from `errors` to `broken`: those raised by one of Ruby's own methods, endless recursion inside a test file, and crashes in a `*_spec.rb` file. The run still fails either way.
- **`failure_location` in JSON can name a different line.** It's now your line nearest the problem, even when that line is in a test. For a test that fails more than once, it describes the most serious failure, and so do `type` and `message`.
- **JSON's `heat_map` can count differently.** Each failure in a test that fails more than once now counts, and slow tests in `inherently_slow_paths` are left out.
- **Text output has a new layout for crashes.** Your files have paths from the project's folder instead of full paths, and `◂` ends the line nearest the crash. Tools should read `--heat-json` instead.
- **Some undocumented methods are gone.** They only drew the old backtrace: the class `Minitest::Heat::Backtrace::LineCount`, and `line_count`, `backtrace_locations`, `backtrace=` and `locations=` on `Minitest::Heat::Output::Backtrace`. `Minitest::Heat::Issue.unexpected_error_message` takes a second argument.

### Added
- Show the run's random seed so a failure that depends on test order can be repeated. Text output starts with a line such as `--seed=12345`, and JSON includes `seed`.
- Show an exception's whole message with `--verbose`.
- Show the command that runs a test again, such as `bin/rails test test/models/order_test.rb:12`, with each error, failure and skip in a Rails run.
- Print each test's name, time and marker with `--verbose`, and why a test was skipped.
- JSON issues include `additional_failures`, a list of the test's other failures, each with its `type`, `message` and `failure_location`. It's empty when a test failed only once.

### Changed
- Point to your code first when a test crashes. `◂` marks your line nearest the crash, and your other lines follow it down to the one in the test. The gems that ran between them share one line, such as `via activerecord, activesupport`, and a gem that raised gets a line of its own. The backtrace used to be its first 20 lines, so gems could push yours out.
  - It shows up to eight of your lines, plus the test's, and counts the rest.
  - Your files have paths from the project's folder, and a line that Ruby lists twice in a row shows once.
  - `--verbose`, or `--backtrace` in Rails, lists every line, including those from outside the test.
  - A crash with none of your lines still shows the first 20.
- On Minitest 6, Heat replaces Rails' failure output, so failure details no longer appear while a Rails run is still going. They're in the report at the end. On Minitest 5 with the full `rails` gem, it already worked this way.
- JSON's `failure_location` is your line nearest the problem, whether it's in a test or not. It used to prefer a line outside a test file, so a block in a test that failed while a helper was calling it pointed to the helper. The location is also used to order issues in text output.
- Label a crash that Ruby's own method raised in a test, such as `Integer('x')`, a broken test on every Ruby. Ruby 3.3 and 3.4 list that method in the backtrace, so there Heat called it an error. Endless recursion inside a test file is a broken test now too. Both move from `errors` to `broken` in JSON's `statistics`, and weigh slightly less in the heat map.
- Label a crash in a `*_spec.rb` file's own code a broken test, as in a `*_test.rb` file. It moves from `errors` to `broken` in JSON's `statistics` too.
- Leave development files, such as CI workflows and tool settings, out of the gem.

### Fixed
- Show the methods behind endless recursion once, with how many times they repeat, such as `(repeats 10,902 times)`. The backtrace printed `(Unrecognized File)` for each one, and the heat map and JSON pointed to the line that started the recursion instead of the one that repeats.
- Name Ruby's own methods in a backtrace, such as `ruby: kernel:325 in Kernel#Integer`, and show the original line for code without a file, such as an `eval`. Both printed `(Unrecognized File)`.
- Point a crash to your code when a helper wraps every test, such as a `run` method in `test_helper.rb`. The heat map listed the helper instead of the tests, and JSON's `failure_location` could name it too.
- Name each test in the heat map when several crash on the same line of a shared `setup`, instead of repeating that line.
- Name the file in a failure's heading when the line it points to is in a different test file.
- Treat a folder whose name only starts like the project's, such as `app-client` beside `app`, as outside the project.
- Fail the run, and show its failures, when you press Ctrl-T on macOS or BSD to check on it before the first failure. Heat reported a passing run and exited with 0.
- Print each failure once in Rails on Minitest 6, instead of once from Rails and once from Heat. On Minitest 5, this happened only when Rails' plugin loaded before Heat's, and Rails' text then got into `--heat-json` too.
- Make `--fail-fast` work in Rails. When Heat's plugin loaded before Rails', as on Minitest 5 with the full `rails` gem, the option was ignored. Otherwise, the run stopped but Heat's report left out the failure.
- Report a test that a crashed parallel Rails process never finished, instead of saying Heat couldn't record it.
- Say when an exception's message was shortened. Text output shows the first line, up to 200 characters, and used to drop the rest silently, such as a validation error's list of problems. JSON already had the whole message.
- Show every failure when one test fails more than once. When an assertion failed and `teardown` then raised, Heat labeled the test an error, showed only the assertion's message, and never mentioned the `teardown` error. Now the error comes first and the assertion is listed beneath it. For these tests, the JSON `type`, `message` and `failure_location` describe the most serious failure instead of the first one. A test that skips and then raises in `teardown` changes the same way: it already failed the run, and now shows why.
- Show an error whose backtrace has no line numbers, instead of saying Heat couldn't display it.
- List failing files in the heat map when other files have several skipped or very slow tests. Those files could take all five places in the list and then not be shown, so the heat map left out failing files or came out empty.
- Rank files in the heat map only by the problems it shows. A file with one failure and several skipped tests came before a file with three failures, and its skipped tests were listed as if they were problems. In a run with skips and no failures, very slow tests did the same.
- List equally serious files in the heat map by path. The order could change from run to run, and so could which files were left out.
- Say how many files the heat map leaves out, such as `(2 more files with problems)`.
- Show the right lines after a test changes folders, or deletes the one it's in. Failures in a file run by its relative path said `(Unrecognized File)`. When the folder was gone, Heat failed a passing run that had a slow test, and lost the details of failures.
- Report failures in a file whose relative path has non-ASCII characters under a non-UTF-8 locale.
- Give a run that was interrupted during a test the JSON `status` `failed`. It said `passed` when the tests that finished had passed.
- Leave slow tests in `inherently_slow_paths` out of JSON's `issues` and `heat_map`. They were listed with the type `success`.
- Print the JSON when a test's name has bytes that aren't valid UTF-8.
- Show the line that failed in a `*_spec.rb` file. Heat showed the line where the test starts.
- Work with plugins that ask Minitest's reporters where to print. When Heat had loaded first, they stopped the run with a `NoMethodError` for `io`. With `--heat-json`, anything they print goes to the same place as the JSON.
- Link to the changelog from the gem's page on RubyGems. The link was broken.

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
