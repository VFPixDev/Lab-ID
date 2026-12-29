#!/bin/sh
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
check_dir=$(mktemp -d)
trap 'rm -rf "$check_dir"' EXIT
cd "$check_dir"
cp "$source_dir"/LabID/LabPolicy.h "$source_dir"/LabID/LabPolicy.m "$source_dir"/tests/PolicyTests.m .
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -L"$(dirname "$(gcc -print-file-name=libobjc.so)")" LabPolicy.m PolicyTests.m -o policy-test $(gnustep-config --base-libs)
./policy-test
