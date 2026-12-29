#!/bin/sh
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
check_dir=$(mktemp -d)
trap 'rm -rf "$check_dir"' EXIT
cd "$check_dir"
cp "$source_dir"/LabID/LabPhotoReturn.h "$source_dir"/LabID/LabPhotoReturn.m "$source_dir"/tests/PhotoReturnTests.m .
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -L"$(dirname "$(gcc -print-file-name=libobjc.so)")" LabPhotoReturn.m PhotoReturnTests.m -o photo-return-test $(gnustep-config --base-libs)
./photo-return-test
