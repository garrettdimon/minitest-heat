# 🔥 Minitest Heat 🔥
Minitest Heat helps you identify problems faster so you can more efficiently resolve test failures by generating a heat map that shows where failures are concentrated.

For a more detailed explanation of Minitest Heat with screenshots, [head over to the wiki for the full story](https://github.com/garrettdimon/minitest-heat/wiki).

Or for some additional insight about priorities and how it works, this [Twitter thread](https://twitter.com/garrettdimon/status/1432703746526560266) is a good read.

## Installation
Add this line to your application's Gemfile:

```ruby
gem 'minitest-heat'
```

And then execute:

    $ bundle install

Or install it yourself as:

    $ gem install minitest-heat

Heat supports Ruby 3.2 and newer with Minitest `>= 5.22.3, < 7`.

Minitest 5 discovers Heat automatically when the gem is available and plugin loading
is enabled. Existing Minitest 5 setups do not need to change.

Minitest 6 requires explicit plugin activation. Add this to your `test_helper.rb`:

```ruby
require 'minitest/autorun'
Minitest.load :heat
```

`require 'minitest/heat'` loads Heat's library and configuration API; it does not
activate the reporter on Minitest 6. Loading the Heat plugin more than once installs
only one reporter.

### Rails

On Minitest 6, load Heat in `test/test_helper.rb` after Rails' own test setup:

```ruby
require 'rails/test_help'
Minitest.load :heat
```

Heat replaces Rails' failure output, so each failure prints once, in the report at the end of the run. Each one includes the command that runs that test again, such as `bin/rails test test/models/order_test.rb:12`. These options work with `bin/rails test`:

- `--fail-fast` stops at the first error or failure, then prints the report.
- `--verbose` prints each test's name as it starts, which shows where a run hangs. With parallel processes, Rails announces a test only after it ends.
- `--defer-output` changes nothing, because Heat always reports at the end.

`--heat-json` needs one more step on Minitest 6. Rails reads the command's options before it finishes loading `test_helper.rb`, so it rejects the option unless Heat is already loaded. Load it at the end of `config/boot.rb` instead:

```ruby
if ARGV.first == 'test'
  require 'minitest'
  Minitest.load :heat
end
```

Rails prints a line such as "Running 80 tests in parallel using 8 processes" before the JSON. Run the tests in one process to leave it out:

```bash
PARALLEL_WORKERS=1 bin/rails test --heat-json > results.json
```

When a system test fails, Rails also prints the path to its screenshot before the JSON, so start reading at the first line that begins with `{`.

Don't combine `--heat-json` with Rails' `--profile`, which prints its table after the JSON.

## Prioritizing Your Work

Minitest Heat surfaces the most impactful problems first so you can fix what matters without scrolling through noise.

### Issue Priority

Issues are displayed in priority order—you'll always see the most critical problems first:

| Priority | Type | Why First |
|----------|------|-----------|
| 1 | **Errors** | Exceptions in source code—your app is broken |
| 2 | **Broken** | Exceptions in test files—fix your tests before trusting them |
| 3 | **Failures** | Assertion failures—the core of what tests catch |
| 4 | **Skipped** | Only shown when no errors/failures—a reminder, not urgent |
| 5 | **Slow/Painful** | Only shown when everything passes—performance cleanup |

You never see skips or slow tests when there are real problems. This keeps you focused on what actually needs fixing.

### Where a Crash Happened

When a test raises an exception, `◂` marks your line nearest the crash. The rest of your lines follow it, down to the one in the test, with the gems that ran between them:

```text
  redis-client: connection_mixin.rb:36 in RedisClient::ConnectionMixin#call
  via sidekiq
  app/models/purge_queue.rb:56 in block in PurgeQueue.add ➜ `conn.sadd(queue_name, urls)` ◂
  via sidekiq, connection_pool
  app/models/purge_queue.rb:55 in PurgeQueue.add ➜ `Sidekiq.redis do |conn|`
  test/models/purge_queue_test.rb:10 in PurgeQueueTest#test_add ➜ `PurgeQueue.add(url)` · Most Recently Modified File
```

A long crash shows up to eight of your lines plus the test's, and says how many it left out. Use `--verbose`, or `--backtrace` in Rails, to see every line.

### The Heat Map

After listing individual issues, the heat map shows where problems are concentrated across your codebase:

- **Files sorted by severity**—most problematic files appear first
- **Line numbers with issue counts**—`42✕3` means 3 issues at line 42
- **Quick hot spot identification**—if one file keeps appearing, that's where to focus

The heat map helps you spot patterns. A single file with many issues often points to a deeper problem worth investigating rather than fixing issues one by one.

## Repeating a Run

Each run starts with its random seed, such as `--seed=12345`. When a failure depends on the order tests run in, use that seed to repeat the order:

```bash
bundle exec rake test TESTOPTS="--seed=12345"
bin/rails test --seed=12345
```

With rake, keep the equals sign. Rake treats a separate number as the name of a file.

## Seeing a Whole Exception

An exception's message can be long, so Heat shows its first line, up to 200 characters, and says when it left something out. Use `--verbose` to see all of it, and every line of the backtrace:

```bash
bundle exec rake test TESTOPTS="--verbose"
```

## Configuration

Minitest Heat provides configurable thresholds for identifying slow tests. By default, tests over 1.0s are considered "slow" and tests over 3.0s are "painfully slow."

Add a configuration block to your `test_helper.rb` after `require 'minitest/heat'`:

```ruby
Minitest::Heat.configure do |config|
  config.slow_threshold = 1.0        # seconds
  config.painfully_slow_threshold = 3.0
end
```

### Inherently Slow Paths

System tests, integration tests, and other browser-driven tests are inherently slower than unit tests. Rather than raising your global thresholds to accommodate them, you can tell Minitest Heat which paths to exclude from slow test reporting. Tests in those directories still run and report errors and failures normally—they just aren't evaluated against the timing thresholds.

```ruby
Minitest::Heat.configure do |config|
  config.inherently_slow_paths = ['test/system', 'test/integration']
end
```

Any test whose file path starts with a listed prefix is excluded. Common paths to consider:

- `test/system` — Rails system tests (browser-driven)
- `test/integration` — Integration tests with broader scope
- `test/e2e` — End-to-end tests

### Example: Gem Development

For a gem with fast unit tests, stricter thresholds catch performance regressions early:

```ruby
Minitest::Heat.configure do |config|
  config.slow_threshold = 0.1
  config.painfully_slow_threshold = 0.5
end
```

## JSON Output

For CI integration, tooling, or programmatic consumption, Minitest Heat can output results as JSON:

```bash
bundle exec rake test TESTOPTS="--heat-json"
```

The JSON output includes:
- **seed** - the random seed, for repeating the run's order
- **statistics** - counts by issue type (errors, broken, failures, skipped, slow, etc.)
- **timing** - total time, tests/second, assertions/second
- **heat_map** - files with issues, sorted by severity weight
- **issues** - detailed issue data with locations and messages

A test can fail more than once, such as when an assertion fails and then `teardown` raises. It's still one issue. The most serious failure comes first (an error, then a failed assertion, then a skip), and the rest are in `additional_failures`, which is empty for most tests. An error whose message can't be read comes after the failed assertions. Shortened here:

```json
{
  "type": "broken",
  "test_class": "OrderTest",
  "test_name": "test_total",
  "message": "RuntimeError: couldn't remove the upload\n    test/order_test.rb:9:in 'OrderTest#teardown'",
  "failure_location": { "file": "test/order_test.rb", "line": 9 },
  "additional_failures": [
    {
      "type": "failure",
      "message": "Expected: 20\n  Actual: 15",
      "failure_location": { "file": "test/order_test.rb", "line": 14 }
    }
  ]
}
```

Each error or failed assertion counts in the heat map, so one test can add several lines to it.

To save the JSON, redirect standard output. Heat reports its own problems, such as a result it couldn't record, on standard error:

```bash
bundle exec rake test TESTOPTS="--heat-json" > results.json
```

## Development
After checking out the repo, run `bin/setup` to install dependencies. Then, run `bundle exec rake test` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

To install this gem onto your local machine, run `bundle exec rake install`. For release instructions, see [RELEASING.md](https://github.com/garrettdimon/minitest-heat/blob/main/RELEASING.md).

### Running Tests

```bash
# Run full test suite
bundle exec rake test

# Run a single test file
bundle exec rake test TEST=test/minitest/heat/issue_test.rb

# Run a single test method
bundle exec rake test TEST=test/minitest/heat/issue_test.rb TESTOPTS="-n /test_error_issue/"
```

### Forcing Test Failures
In order to easily see how Minitest Heat handles different combinations of different types of failures, the following environment variables can be used to force failures.

```bash
IMPLODE=true           # Every possible type of failure, skip, and slow is generated
FORCE_EXCEPTIONS=true  # Only exception-triggered failures
FORCE_FAILURES=true    # Only standard assertion failures
FORCE_SKIPS=true       # No errors, just the skipped tests
FORCE_SLOWS=true       # No errors or skipped tests, just slow tests
```

So to see the full context of a test suite, `IMPLODE=true bundle exec rake` will work its magic.

### Testing Minitest compatibility

The development lockfile retains Minitest 5.27.0. To select another supported version
in a disposable checkout, use the same runner as CI:

```sh
export MINITEST_VERSION='~> 6.0'
export BUNDLE_FROZEN=false BUNDLE_DEPLOYMENT=false
bundle lock --update minitest
bundle install
CI=true bundle exec rake test
```

Use `~> 5.0` for the latest Minitest 5, or `= 5.22.3` / `= 6.0.0` for the supported
boundaries. These commands update that checkout's lockfile; do not commit those
version-selection changes. CI tests the latest 5.x and 6.x on Ruby 3.2–4.0 and both
Minitest boundaries on Ruby 3.2. All of those jobs must pass before release. CI also
tries the Ruby 4.1 preview, where a failure doesn't block a release.

## Contributing
Bug reports and pull requests are welcome on GitHub at https://github.com/garrettdimon/minitest-heat. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [code of conduct](https://github.com/garrettdimon/minitest-heat/blob/main/CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct
Everyone interacting in the Minitest::Heat project's codebases, issue trackers, chat rooms and mailing lists is expected to follow the [code of conduct](https://github.com/garrettdimon/minitest-heat/blob/main/CODE_OF_CONDUCT.md).
