#!/bin/bash
# Fails if the finished app contains any way to go online. Run by build.sh on every build.
set -euo pipefail
found="$(nm -u "$1" | grep -E '_(socket|connect|send|sendto|recv|recvfrom|bind|listen|getaddrinfo|gethostbyname)$|_nw_|NSURLSession|NSURLConnection|CFHTTP|CFSocket|CFStreamCreatePair|URLSession|URLRequest|WKWebView' || true)"
if [ -n "$found" ]; then echo "Network code found:"; echo "$found"; exit 1; fi
echo "Offline check passed: no network functions in the app."
