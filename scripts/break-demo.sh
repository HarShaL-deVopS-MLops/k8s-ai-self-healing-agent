#!/usr/bin/env bash
# Deliberately breaks both demo deployments so you can watch the agent heal them.
set -euo pipefail
NS="${SCAN_NAMESPACE:-self-healing-lab}"

echo "Breaking self-healing-crash-demo (CrashLoopBackOff)..."
kubectl -n "$NS" patch deployment self-healing-crash-demo --type=strategic -p \
  '{"spec":{"template":{"spec":{"containers":[{"name":"crash-test","image":"busybox:1.36","command":["sh","-c","exit 1"]}]}}}}'

echo "Breaking self-healing-demo (ImagePullBackOff)..."
kubectl -n "$NS" set image deployment/self-healing-demo \
  nginx=nginx:does-not-exist-self-healing-test

echo "Done. Watch with: kubectl -n $NS get pods -w"
