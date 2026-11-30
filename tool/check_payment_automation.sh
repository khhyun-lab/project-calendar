#!/bin/sh
# Compiles the iOS payment automation code for the Mac and runs its checks.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/aios-payment-check"
xcrun swiftc -target arm64-apple-macos14 -module-name PaymentCheck -o "$out" \
  ios/Runner/PaymentNotificationAutomation.swift tool/payment_automation_check/main.swift
"$out"
