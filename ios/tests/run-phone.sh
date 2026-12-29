#!/bin/sh
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
check_dir=$(mktemp -d)
trap 'rm -rf "$check_dir"' EXIT
cd "$check_dir"
cp "$source_dir"/LabID/LabPhoneFlow.h "$source_dir"/LabID/LabPhoneFlow.m "$source_dir"/tests/PhoneTests.m .
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -L"$(dirname "$(gcc -print-file-name=libobjc.so)")" LabPhoneFlow.m PhoneTests.m -o phone-test $(gnustep-config --base-libs)
./phone-test
