# Stress Tester

A small Bash script that fires a saved `curl` request many times in parallel
and reports how an HTTP API responds: status-code distribution, throughput, and
the request number where rate limiting (HTTP 429) starts.

It's meant for quickly checking an API gateway's rate-limit tier or verifying
that a quota change took effect, without installing a load-testing tool. It is
not a benchmarking framework: there are no latency percentiles, ramp-up
profiles, or distributed workers.

- **Input:** a `.curl` file holding one `curl` command (copied from your
  browser's dev tools, Postman, etc.)
- **Output:** a summary in the terminal, plus every response body and header
  set saved to `stress-test-results-<timestamp>/`
- **Dependencies:** `bash`, `curl`, `xargs`, `bc`. Nothing to install.

> **Only test endpoints you own or have permission to load-test.** Your
> `.curl` files usually contain API keys or tokens. Both `*.curl` and the
> results directories are gitignored, so keep it that way.

## Usage

```bash
./stress-test.sh <curl-file> [concurrency] [total-requests]
```

## Examples

```bash
# Test with defaults (50 concurrent, 100 requests)
./stress-test.sh my-api.curl

# Test with 50 concurrent, 600 total requests
./stress-test.sh my-api.curl 50 600

# Light test with 5 concurrent, 20 requests
./stress-test.sh my-api.curl 5 20
```

## Creating a Curl File

Create a `.curl` file with your request:

```bash
# my-api.curl
curl -X GET 'https://api.example.com/data' \
  --header 'Authorization: Bearer YOUR_TOKEN'
```

**Notes:**
- Lines starting with `#` are ignored (comments)
- Multi-line curl commands are supported
- The script extracts and executes the curl command

## Output

```
==========================================
           STRESS TEST RESULTS
==========================================

Total requests:      600
Concurrency:         50
Duration:            45s
Requests/sec:        13.33

------------------------------------------
Response Status Codes
------------------------------------------
  200 OK:            100
  429 Rate Limit:    500
  Other errors:      0

------------------------------------------
Rate Limit Analysis
------------------------------------------
  First 429 at:      request #101
  Approx threshold:  ~100 requests

==========================================
⚠ Rate limit at or below 100
```

## How It Works

1. Reads the curl command from your file
2. Executes `N` requests with `C` concurrent workers using `xargs -P`
3. Captures HTTP status codes from each request
4. Reports statistics and rate limit threshold

## Requirements

- bash
- curl
- bc (for calculations)
- xargs

## Tips

- **Start small:** Test with 20 requests first to verify everything works
- **Check the endpoint:** Make sure a single request works before load testing
- **Rate limits:** The script identifies when 429 responses start appearing

## License

[MIT](LICENSE)
