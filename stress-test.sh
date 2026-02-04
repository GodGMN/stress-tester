#!/bin/bash

# Stress test script for API endpoints
# Usage: ./stress-test.sh <curl-file> [concurrency] [total-requests]

set -e

# Default values
CONCURRENCY=${2:-50}
TOTAL_REQUESTS=${3:-100}
CURL_FILE="$1"

# Show usage
usage() {
    echo "Usage: $0 <curl-file> [concurrency] [total-requests]"
    echo ""
    echo "Examples:"
    echo "  $0 target.curl"
    echo "  $0 target.curl 50 600"
    exit 1
}

# Check arguments
if [[ $# -lt 1 ]]; then
    usage
fi

if [[ ! -f "$CURL_FILE" ]]; then
    echo "Error: Curl file not found: $CURL_FILE"
    exit 1
fi

echo "Stress Test Configuration"
echo "  Curl file:      $CURL_FILE"
echo "  Concurrency:    $CONCURRENCY"
echo "  Total requests: $TOTAL_REQUESTS"
echo ""

# Read curl command (remove comments, empty lines, and line continuation backslashes)
CURL_CMD=$(grep -v '^[[:space:]]*#' "$CURL_FILE" | grep -v '^[[:space:]]*$' | sed 's/[[:space:]]*\\$//' | tr '\n' ' ')

if [[ -z "$CURL_CMD" ]]; then
    echo "Error: Curl file is empty (after removing comments)"
    exit 1
fi

echo "Curl command loaded"
echo ""

# Create temp file and output directory
RESULTS_FILE=$(mktemp)
OUTPUT_DIR="stress-test-results-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUTPUT_DIR"
trap "rm -f '$RESULTS_FILE'" EXIT

echo "Results will be saved to: $OUTPUT_DIR/"
echo ""

# Function to make a single request
make_request() {
    local id=$1
    local http_code
    local output_file="$OUTPUT_DIR/request-${id}.json"
    local headers_file="$OUTPUT_DIR/request-${id}.headers"
    
    # Make request and capture response body and status code
    http_code=$(eval "$CURL_CMD" -s -D "$headers_file" -o "$output_file" -w "%{http_code}" 2>/dev/null || echo "000")
    
    # Rename files to include status code
    mv "$output_file" "$OUTPUT_DIR/request-${id}-${http_code}.json"
    mv "$headers_file" "$OUTPUT_DIR/request-${id}-${http_code}.headers"
    
    echo "${id},${http_code}"
}

export -f make_request
export CURL_CMD
export OUTPUT_DIR

echo "Starting stress test..."
START_TIME=$(date +%s)

seq 1 "$TOTAL_REQUESTS" | xargs -P "$CONCURRENCY" -I {} bash -c 'make_request "$@"' _ {} >> "$RESULTS_FILE"

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))
REQ_PER_SEC=$(echo "scale=2; $TOTAL_REQUESTS / $DURATION" | bc)

echo "Analyzing results..."
echo ""

SUCCESS_COUNT=$(grep -c ',200$' "$RESULTS_FILE" 2>/dev/null || true)
RATE_LIMIT_COUNT=$(grep -c ',429$' "$RESULTS_FILE" 2>/dev/null || true)
ERROR_COUNT=$(grep -v ',200$' "$RESULTS_FILE" 2>/dev/null | grep -v ',429$' | wc -l | xargs)

FIRST_429=$(grep ',429$' "$RESULTS_FILE" 2>/dev/null | head -1 | cut -d, -f1 || true)

echo "=========================================="
echo "           STRESS TEST RESULTS"
echo "=========================================="
echo ""
echo "Total requests:      $TOTAL_REQUESTS"
echo "Concurrency:         $CONCURRENCY"
echo "Duration:            ${DURATION}s"
echo "Requests/sec:        $REQ_PER_SEC"
echo ""
echo "------------------------------------------"
echo "Response Status Codes"
echo "------------------------------------------"
echo "  200 OK:            $SUCCESS_COUNT"
echo "  429 Rate Limit:    $RATE_LIMIT_COUNT"
echo "  Other errors:      $ERROR_COUNT"
echo ""

echo "------------------------------------------"
echo "All Status Code Distribution"
echo "------------------------------------------"
cut -d, -f2 "$RESULTS_FILE" | sort | uniq -c | sort -rn | while read count code; do
    printf "  %s: %s\n" "$code" "$count"
done
echo ""

echo "------------------------------------------"
echo "Rate Limit Analysis"
echo "------------------------------------------"
if [[ -n "$FIRST_429" ]]; then
    THRESHOLD=$((FIRST_429 - 1))
    echo "  First 429 at:      request #$FIRST_429"
    echo "  Approx threshold:  ~$THRESHOLD requests"
else
    echo "  No rate limiting detected"
fi

echo ""
echo "=========================================="

if [[ "$RATE_LIMIT_COUNT" -eq 0 ]]; then
    echo "✓ No rate limiting detected"
    echo "  Threshold appears to be >$TOTAL_REQUESTS"
elif [[ -n "$FIRST_429" ]] && [[ "$FIRST_429" -gt 500 ]]; then
    echo "✓ Rate limit appears increased (>500)"
else
    echo "⚠ Rate limit at or below 100"
fi

echo ""
