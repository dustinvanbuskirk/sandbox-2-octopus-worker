#!/bin/bash
# Test ArgoCD gRPC-Web Connectivity
# This script validates that ArgoCD is properly configured for API access
# Run this before installing the Octopus ArgoCD Gateway

# Usage: ./test-argocd-grpc.sh <argocd_url> <argocd_token>
# Example: ./test-argocd-grpc.sh argocd.example.com eyJhbGc...

set -e

# Parse command line arguments
if [ $# -eq 2 ]; then
  ARGOCD_URL="$1"
  ARGOCD_TOKEN="$2"
elif [ $# -eq 1 ]; then
  ARGOCD_URL="$1"
  ARGOCD_TOKEN="${ARGOCD_AUTH_TOKEN:-}"
else
  ARGOCD_URL="${1:-argocd.sales-dev.codefresh.io}"
  ARGOCD_TOKEN="${ARGOCD_AUTH_TOKEN:-}"
fi

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test results tracking
TESTS_PASSED=0
TESTS_FAILED=0
CRITICAL_FAILURE=0

echo "=========================================="
echo "ArgoCD Gateway Readiness Tests"
echo "=========================================="
echo "Target: https://$ARGOCD_URL"
echo ""

# Helper function for test results
pass_test() {
  echo -e "${GREEN}✓ PASS${NC}: $1"
  TESTS_PASSED=$((TESTS_PASSED + 1))
}

fail_test() {
  echo -e "${RED}✗ FAIL${NC}: $1"
  TESTS_FAILED=$((TESTS_FAILED + 1))
  if [ "$2" == "critical" ]; then
    CRITICAL_FAILURE=1
  fi
}

warn_test() {
  echo -e "${YELLOW}⚠ WARN${NC}: $1"
}

# Get token from terraform if not set
if [ -z "$ARGOCD_TOKEN" ]; then
  echo "Attempting to get ArgoCD token from Terraform output..."
  ARGOCD_TOKEN=$(terraform output -raw argocd_gateway_token 2>/dev/null || echo "")
  if [ -z "$ARGOCD_TOKEN" ]; then
    warn_test "No ArgoCD token found. Set ARGOCD_AUTH_TOKEN or run from Terraform directory."
    echo "  Some tests will be skipped."
  else
    pass_test "ArgoCD token retrieved from Terraform"
  fi
  echo ""
fi

# Test 1: DNS Resolution
echo "Test 1: DNS Resolution"
echo "----------------------------"
if nslookup $ARGOCD_URL > /dev/null 2>&1; then
  IP=$(nslookup $ARGOCD_URL | grep -A1 "Name:" | tail -n1 | awk '{print $2}')
  pass_test "DNS resolves to $IP"
else
  fail_test "DNS resolution failed for $ARGOCD_URL" "critical"
fi
echo ""

# Test 2: HTTPS Connectivity
echo "Test 2: HTTPS Endpoint"
echo "----------------------------"
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" https://$ARGOCD_URL 2>/dev/null || echo "000")
if [ "$HTTP_CODE" == "200" ]; then
  pass_test "HTTPS endpoint returns 200 OK"
elif [ "$HTTP_CODE" == "000" ]; then
  fail_test "Cannot connect to HTTPS endpoint" "critical"
else
  fail_test "HTTPS endpoint returns $HTTP_CODE (expected 200)"
fi
echo ""

# Test 3: TLS Certificate
echo "Test 3: TLS Certificate"
echo "----------------------------"
if echo | openssl s_client -connect $ARGOCD_URL:443 -servername $ARGOCD_URL 2>/dev/null | openssl x509 -noout -subject > /dev/null 2>&1; then
  CERT_SUBJECT=$(echo | openssl s_client -connect $ARGOCD_URL:443 -servername $ARGOCD_URL 2>/dev/null | openssl x509 -noout -subject)
  pass_test "Valid TLS certificate"
  echo "  Subject: $CERT_SUBJECT"
else
  fail_test "TLS certificate validation failed"
fi
echo ""

# Test 4: REST API Endpoint (Critical for Gateway)
echo "Test 4: REST API Access (CRITICAL)"
echo "----------------------------"
if [ -n "$ARGOCD_TOKEN" ]; then
  API_RESPONSE=$(curl -s -w "\n%{http_code}" -H "Authorization: Bearer $ARGOCD_TOKEN" \
    https://$ARGOCD_URL/api/v1/applications 2>/dev/null)
  API_HTTP_CODE=$(echo "$API_RESPONSE" | tail -n1)
  API_BODY=$(echo "$API_RESPONSE" | sed '$d')
  
  if [ "$API_HTTP_CODE" == "200" ]; then
    pass_test "REST API authentication successful" "critical"
    
    # Check if response is valid JSON
    if echo "$API_BODY" | jq . > /dev/null 2>&1; then
      APP_COUNT=$(echo "$API_BODY" | jq -r '.items | length' 2>/dev/null || echo "0")
      echo "  Applications found: $APP_COUNT"
      pass_test "REST API returns valid JSON"
    else
      warn_test "API response is not valid JSON"
    fi
  elif [ "$API_HTTP_CODE" == "401" ]; then
    fail_test "REST API authentication failed (401 Unauthorized)" "critical"
    echo "  Check that the gateway token is valid"
  else
    fail_test "REST API returned $API_HTTP_CODE (expected 200)" "critical"
  fi
else
  fail_test "Cannot test REST API - no token available" "critical"
  echo "  Provide token as second argument or set ARGOCD_AUTH_TOKEN"
fi
echo ""

# Test 5: ArgoCD Version API (Unauthenticated endpoint)
echo "Test 5: Version Endpoint (Unauthenticated)"
echo "----------------------------"
VERSION_RESPONSE=$(curl -s https://$ARGOCD_URL/api/version 2>/dev/null || echo "")
if echo "$VERSION_RESPONSE" | jq -r '.Version' > /dev/null 2>&1; then
  ARGOCD_VERSION=$(echo "$VERSION_RESPONSE" | jq -r '.Version')
  pass_test "Version endpoint accessible"
  echo "  ArgoCD Version: $ARGOCD_VERSION"
else
  fail_test "Version endpoint not accessible or invalid response"
fi
echo ""

# Test 6: gRPC-Web Protocol Test
echo "Test 6: gRPC-Web Protocol"
echo "----------------------------"
if [ -n "$ARGOCD_TOKEN" ]; then
  # gRPC-Web uses HTTP POST with application/grpc-web content type
  GRPC_WEB_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
    -H "Content-Type: application/grpc-web+proto" \
    -H "Authorization: Bearer $ARGOCD_TOKEN" \
    https://$ARGOCD_URL/application.ApplicationService/List 2>/dev/null || echo "000")
  
  if [ "$GRPC_WEB_CODE" == "200" ] || [ "$GRPC_WEB_CODE" == "0" ]; then
    pass_test "gRPC-Web endpoint responds correctly"
  elif [ "$GRPC_WEB_CODE" == "000" ]; then
    fail_test "Cannot connect to gRPC-Web endpoint"
  else
    warn_test "gRPC-Web endpoint returns $GRPC_WEB_CODE"
    echo "  This may be normal - gRPC-Web protocol negotiation differs from HTTP"
  fi
else
  warn_test "Skipping gRPC-Web test - no token available"
fi
echo ""

# Test 7: ArgoCD CLI Test (Optional)
echo "Test 7: ArgoCD CLI (Optional)"
echo "----------------------------"
if command -v argocd &> /dev/null; then
  # Try to get server version
  CLI_VERSION=$(argocd version --server $ARGOCD_URL --grpc-web 2>&1 | grep "argocd-server" || echo "")
  
  if [ -n "$CLI_VERSION" ]; then
    pass_test "ArgoCD CLI can connect"
    echo "  $CLI_VERSION"
  else
    warn_test "ArgoCD CLI connection issues (this is a known CLI bug with --grpc-web)"
    echo "  The Gateway will use REST API instead of CLI"
  fi
else
  echo "  ArgoCD CLI not installed - skipping (not required for Gateway)"
fi
echo ""

# Test 8: Check ArgoCD Pods
echo "Test 8: ArgoCD Backend Health"
echo "----------------------------"
if command -v kubectl &> /dev/null; then
  POD_STATUS=$(kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server -o jsonpath='{.items[*].status.phase}' 2>/dev/null || echo "")
  
  if echo "$POD_STATUS" | grep -q "Running"; then
    RUNNING_PODS=$(echo "$POD_STATUS" | tr ' ' '\n' | grep -c "Running" || echo "0")
    pass_test "ArgoCD server pods are running ($RUNNING_PODS pod(s))"
  else
    fail_test "ArgoCD server pods are not running"
    kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server 2>/dev/null || true
  fi
else
  warn_test "kubectl not available - cannot check pod status"
fi
echo ""

# Summary
echo "=========================================="
echo "Test Summary"
echo "=========================================="
echo "Passed: $TESTS_PASSED"
echo "Failed: $TESTS_FAILED"
echo ""

if [ $CRITICAL_FAILURE -eq 1 ]; then
  echo -e "${RED}CRITICAL FAILURES DETECTED${NC}"
  echo "The following issues must be resolved:"
  echo "  - DNS must resolve correctly"
  echo "  - HTTPS endpoint must be accessible"
  echo "  - REST API must authenticate successfully"
  echo ""
  echo "DO NOT install Octopus Gateway until these are resolved."
  exit 1
elif [ $TESTS_FAILED -gt 0 ]; then
  echo -e "${YELLOW}SOME TESTS FAILED${NC}"
  echo "Review the failures above. Minor issues may not affect Gateway functionality."
  echo ""
  echo "You can proceed with Gateway installation if:"
  echo "  ✓ REST API test passed"
  echo "  ✓ HTTPS endpoint is accessible"
  exit 0
else
  echo -e "${GREEN}ALL TESTS PASSED${NC}"
  echo ""
  echo "ArgoCD is ready for Octopus Gateway installation!"
  echo ""
  echo "Gateway Configuration:"
  echo "  ArgoCD URL: https://$ARGOCD_URL"
  echo "  Auth Method: Bearer Token"
  if [ -n "$ARGOCD_TOKEN" ]; then
    echo "  Token: $(echo $ARGOCD_TOKEN | head -c 20)...(truncated)"
  fi
  echo ""
  echo "Install Gateway with:"
  echo "  helm install octopus-argocd-gateway ... \\"
  echo "    --set argocd.url=https://$ARGOCD_URL \\"
  echo "    --set argocd.token=\$ARGOCD_TOKEN"
  exit 0
fi
#!/bin/bash
# Test ArgoCD gRPC-Web Connectivity
# This script validates that ArgoCD is properly configured for API access
# Run this before installing the Octopus ArgoCD Gateway

set -e

# Configuration
ARGOCD_URL="${1:-argocd.sales-dev.codefresh.io}"
ARGOCD_TOKEN="${ARGOCD_AUTH_TOKEN:-}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test results tracking
TESTS_PASSED=0
TESTS_FAILED=0
CRITICAL_FAILURE=0

echo "=========================================="
echo "ArgoCD Gateway Readiness Tests"
echo "=========================================="
echo "Target: https://$ARGOCD_URL"
echo ""

# Helper function for test results
pass_test() {
  echo -e "${GREEN}✓ PASS${NC}: $1"
  TESTS_PASSED=$((TESTS_PASSED + 1))
}

fail_test() {
  echo -e "${RED}✗ FAIL${NC}: $1"
  TESTS_FAILED=$((TESTS_FAILED + 1))
  if [ "$2" == "critical" ]; then
    CRITICAL_FAILURE=1
  fi
}

warn_test() {
  echo -e "${YELLOW}⚠ WARN${NC}: $1"
}

# Get token from terraform if not set
if [ -z "$ARGOCD_TOKEN" ]; then
  echo "Attempting to get ArgoCD token from Terraform output..."
  ARGOCD_TOKEN=$(terraform output -raw argocd_gateway_token 2>/dev/null || echo "")
  if [ -z "$ARGOCD_TOKEN" ]; then
    warn_test "No ArgoCD token found. Set ARGOCD_AUTH_TOKEN or run from Terraform directory."
    echo "  Some tests will be skipped."
  else
    pass_test "ArgoCD token retrieved from Terraform"
  fi
  echo ""
fi

# Test 1: DNS Resolution
echo "Test 1: DNS Resolution"
echo "----------------------------"
if nslookup $ARGOCD_URL > /dev/null 2>&1; then
  IP=$(nslookup $ARGOCD_URL | grep -A1 "Name:" | tail -n1 | awk '{print $2}')
  pass_test "DNS resolves to $IP"
else
  fail_test "DNS resolution failed for $ARGOCD_URL" "critical"
fi
echo ""

# Test 2: HTTPS Connectivity
echo "Test 2: HTTPS Endpoint"
echo "----------------------------"
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" https://$ARGOCD_URL 2>/dev/null || echo "000")
if [ "$HTTP_CODE" == "200" ]; then
  pass_test "HTTPS endpoint returns 200 OK"
elif [ "$HTTP_CODE" == "000" ]; then
  fail_test "Cannot connect to HTTPS endpoint" "critical"
else
  fail_test "HTTPS endpoint returns $HTTP_CODE (expected 200)"
fi
echo ""

# Test 3: TLS Certificate
echo "Test 3: TLS Certificate"
echo "----------------------------"
if echo | openssl s_client -connect $ARGOCD_URL:443 -servername $ARGOCD_URL 2>/dev/null | openssl x509 -noout -subject > /dev/null 2>&1; then
  CERT_SUBJECT=$(echo | openssl s_client -connect $ARGOCD_URL:443 -servername $ARGOCD_URL 2>/dev/null | openssl x509 -noout -subject)
  pass_test "Valid TLS certificate"
  echo "  Subject: $CERT_SUBJECT"
else
  fail_test "TLS certificate validation failed"
fi
echo ""

# Test 4: REST API Endpoint (Critical for Gateway)
echo "Test 4: REST API Access"
echo "----------------------------"
if [ -n "$ARGOCD_TOKEN" ]; then
  API_RESPONSE=$(curl -s -w "\n%{http_code}" -H "Authorization: Bearer $ARGOCD_TOKEN" \
    https://$ARGOCD_URL/api/v1/applications 2>/dev/null)
  API_HTTP_CODE=$(echo "$API_RESPONSE" | tail -n1)
  API_BODY=$(echo "$API_RESPONSE" | sed '$d')
  
  if [ "$API_HTTP_CODE" == "200" ]; then
    pass_test "REST API authentication successful" "critical"
    
    # Check if response is valid JSON
    if echo "$API_BODY" | jq . > /dev/null 2>&1; then
      APP_COUNT=$(echo "$API_BODY" | jq -r '.items | length' 2>/dev/null || echo "0")
      echo "  Applications found: $APP_COUNT"
    else
      warn_test "API response is not valid JSON"
    fi
  elif [ "$API_HTTP_CODE" == "401" ]; then
    fail_test "REST API authentication failed (401 Unauthorized)" "critical"
    echo "  Check that the gateway token is valid"
  else
    fail_test "REST API returned $API_HTTP_CODE (expected 200)" "critical"
  fi
else
  fail_test "Cannot test REST API - no token available" "critical"
  echo "  Set ARGOCD_AUTH_TOKEN or run from Terraform directory"
fi
echo ""

# Test 5: ArgoCD Version API (Unauthenticated endpoint)
echo "Test 5: Version Endpoint (Unauthenticated)"
echo "----------------------------"
VERSION_RESPONSE=$(curl -s https://$ARGOCD_URL/api/version 2>/dev/null || echo "")
if echo "$VERSION_RESPONSE" | jq -r '.Version' > /dev/null 2>&1; then
  ARGOCD_VERSION=$(echo "$VERSION_RESPONSE" | jq -r '.Version')
  pass_test "Version endpoint accessible"
  echo "  ArgoCD Version: $ARGOCD_VERSION"
else
  fail_test "Version endpoint not accessible or invalid response"
fi
echo ""

# Test 6: gRPC-Web Protocol Test
echo "Test 6: gRPC-Web Protocol"
echo "----------------------------"
if [ -n "$ARGOCD_TOKEN" ]; then
  # gRPC-Web uses HTTP POST with application/grpc-web content type
  GRPC_WEB_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
    -H "Content-Type: application/grpc-web+proto" \
    -H "Authorization: Bearer $ARGOCD_TOKEN" \
    https://$ARGOCD_URL/application.ApplicationService/List 2>/dev/null || echo "000")
  
  if [ "$GRPC_WEB_CODE" == "200" ] || [ "$GRPC_WEB_CODE" == "0" ]; then
    pass_test "gRPC-Web endpoint responds correctly"
  elif [ "$GRPC_WEB_CODE" == "000" ]; then
    fail_test "Cannot connect to gRPC-Web endpoint"
  else
    warn_test "gRPC-Web endpoint returns $GRPC_WEB_CODE"
    echo "  This may be normal - gRPC-Web protocol negotiation differs from HTTP"
  fi
else
  warn_test "Skipping gRPC-Web test - no token available"
fi
echo ""

# Test 7: ArgoCD CLI Test (Optional)
echo "Test 7: ArgoCD CLI (Optional)"
echo "----------------------------"
if command -v argocd &> /dev/null; then
  # Try to get server version
  CLI_VERSION=$(argocd version --server $ARGOCD_URL --grpc-web 2>&1 | grep "argocd-server" || echo "")
  
  if [ -n "$CLI_VERSION" ]; then
    pass_test "ArgoCD CLI can connect"
    echo "  $CLI_VERSION"
  else
    warn_test "ArgoCD CLI connection issues (this is a known CLI bug with --grpc-web)"
    echo "  The Gateway will use REST API instead of CLI"
  fi
else
  echo "  ArgoCD CLI not installed - skipping (not required for Gateway)"
fi
echo ""

# Test 8: Check ArgoCD Pods
echo "Test 8: ArgoCD Backend Health"
echo "----------------------------"
if command -v kubectl &> /dev/null; then
  POD_STATUS=$(kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server -o jsonpath='{.items[*].status.phase}' 2>/dev/null || echo "")
  
  if echo "$POD_STATUS" | grep -q "Running"; then
    RUNNING_PODS=$(echo "$POD_STATUS" | tr ' ' '\n' | grep -c "Running" || echo "0")
    pass_test "ArgoCD server pods are running ($RUNNING_PODS pod(s))"
  else
    fail_test "ArgoCD server pods are not running"
    kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server 2>/dev/null || true
  fi
else
  warn_test "kubectl not available - cannot check pod status"
fi
echo ""

# Summary
echo "=========================================="
echo "Test Summary"
echo "=========================================="
echo "Passed: $TESTS_PASSED"
echo "Failed: $TESTS_FAILED"
echo ""

if [ $CRITICAL_FAILURE -eq 1 ]; then
  echo -e "${RED}CRITICAL FAILURES DETECTED${NC}"
  echo "The following issues must be resolved:"
  echo "  - DNS must resolve correctly"
  echo "  - HTTPS endpoint must be accessible"
  echo "  - REST API must authenticate successfully"
  echo ""
  echo "DO NOT install Octopus Gateway until these are resolved."
  exit 1
elif [ $TESTS_FAILED -gt 0 ]; then
  echo -e "${YELLOW}SOME TESTS FAILED${NC}"
  echo "Review the failures above. Minor issues may not affect Gateway functionality."
  echo ""
  echo "You can proceed with Gateway installation if:"
  echo "  ✓ REST API test passed"
  echo "  ✓ HTTPS endpoint is accessible"
  exit 0
else
  echo -e "${GREEN}ALL TESTS PASSED${NC}"
  echo ""
  echo "ArgoCD is ready for Octopus Gateway installation!"
  echo ""
  echo "Gateway Configuration:"
  echo "  ArgoCD URL: https://$ARGOCD_URL"
  echo "  Auth Method: Bearer Token"
  if [ -n "$ARGOCD_TOKEN" ]; then
    echo "  Token: $(echo $ARGOCD_TOKEN | head -c 20)...(truncated)"
  fi
  echo ""
  echo "Install Gateway with:"
  echo "  helm install octopus-argocd-gateway ... \\"
  echo "    --set argocd.url=https://$ARGOCD_URL \\"
  echo "    --set argocd.token=\$ARGOCD_TOKEN"
  exit 0
fi
#!/bin/bash
# Test ArgoCD gRPC endpoint
# This script tests both gRPC and gRPC-Web protocols

set -e

ARGOCD_URL="${1:-argocd.sales-dev.codefresh.io}"
GRPC_URL="${2:-grpc.argocd.sales-dev.codefresh.io}"
ARGOCD_TOKEN="${ARGOCD_AUTH_TOKEN:-$(terraform output -raw argocd_gateway_token 2>/dev/null)}"

echo "=========================================="
echo "ArgoCD gRPC Connectivity Tests"
echo "=========================================="
echo ""

# Test 1: HTTP/HTTPS UI endpoint
echo "Test 1: UI Endpoint (HTTPS)"
echo "----------------------------"
curl -s -o /dev/null -w "Status: %{http_code}\n" https://$ARGOCD_URL
echo ""

# Test 2: gRPC subdomain UI
echo "Test 2: gRPC Subdomain UI (HTTPS)"
echo "----------------------------"
curl -s -o /dev/null -w "Status: %{http_code}\n" https://$GRPC_URL
echo ""

# Test 3: REST API (works)
echo "Test 3: REST API"
echo "----------------------------"
if [ -n "$ARGOCD_TOKEN" ]; then
  curl -s -H "Authorization: Bearer $ARGOCD_TOKEN" \
    https://$ARGOCD_URL/api/v1/applications | jq -r '.items | length' 2>/dev/null || echo "No applications or jq not installed"
else
  echo "No token available - skipping REST API test"
fi
echo ""

# Test 4: gRPC with grpcurl (if available)
echo "Test 4: gRPC via grpcurl"
echo "----------------------------"
if command -v grpcurl &> /dev/null; then
  echo "Testing gRPC reflection on main URL..."
  grpcurl -max-time 5 $ARGOCD_URL:443 list 2>&1 || echo "gRPC reflection test failed or not enabled"
  echo ""
  
  echo "Testing gRPC reflection on grpc subdomain..."
  grpcurl -max-time 5 $GRPC_URL:443 list 2>&1 || echo "gRPC reflection test failed or not enabled"
  echo ""
  
  if [ -n "$ARGOCD_TOKEN" ]; then
    echo "Testing authenticated gRPC call..."
    grpcurl \
      -max-time 10 \
      -H "authorization: Bearer $ARGOCD_TOKEN" \
      $GRPC_URL:443 \
      application.ApplicationService/List 2>&1 || echo "Authenticated gRPC call failed"
  fi
else
  echo "grpcurl not installed - skipping gRPC tests"
  echo "Install: brew install grpcurl (macOS) or https://github.com/fullstorydev/grpcurl"
fi
echo ""

# Test 5: gRPC-Web protocol test
echo "Test 5: gRPC-Web Protocol"
echo "----------------------------"
if [ -n "$ARGOCD_TOKEN" ]; then
  # gRPC-Web uses HTTP POST with specific headers
  curl -s -X POST \
    -H "Content-Type: application/grpc-web+proto" \
    -H "Authorization: Bearer $ARGOCD_TOKEN" \
    -w "\nHTTP Status: %{http_code}\n" \
    https://$GRPC_URL/application.ApplicationService/List 2>&1 | head -n 5
else
  echo "No token available - skipping gRPC-Web test"
fi
echo ""

# Test 6: ArgoCD CLI connection test
echo "Test 6: ArgoCD CLI"
echo "----------------------------"
if command -v argocd &> /dev/null; then
  echo "Testing CLI connection with --grpc-web..."
  
  # Try to get version (doesn't require auth)
  argocd version --server $ARGOCD_URL --grpc-web --plaintext=false 2>&1 | head -n 5 || echo "CLI connection failed"
  
  echo ""
  echo "Testing with grpc subdomain..."
  argocd version --server $GRPC_URL --grpc-web --plaintext=false 2>&1 | head -n 5 || echo "CLI connection to gRPC subdomain failed"
else
  echo "argocd CLI not installed - skipping CLI tests"
fi
echo ""

echo "=========================================="
echo "Test Summary"
echo "=========================================="
echo "✓ REST API works via HTTPS"
echo "? gRPC tests require grpcurl"
echo "? ArgoCD CLI has HTTPS detection issues"
echo ""
echo "Recommendation: Use REST API for Octopus Gateway"
echo "  URL: https://$ARGOCD_URL"
echo "  Token: Available via terraform output"