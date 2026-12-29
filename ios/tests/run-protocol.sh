#!/bin/sh
# Run in the existing GNUstep test image if the registry is temporarily offline.
# Input mount is read-only; all generated files belong to the disposable container.
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
check_dir=$(mktemp -d)
trap 'rm -rf "$check_dir"' EXIT
cd "$check_dir"
cp "$source_dir"/LabID/LabCore.h "$source_dir"/LabID/LabProtocol.m "$source_dir"/LabID/LabLoginFlow.h "$source_dir"/LabID/LabLoginFlow.c "$source_dir"/tests/ProtocolTests.m .
awk 'NR==1{print} /^NSData \*LabFrame/,/^@interface/{if($0!~/^@interface/)print}' LabCore.h > Protocol.h
sed -i 's/"LabCore.h"/"Protocol.h"/' LabProtocol.m ProtocolTests.m
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" LabProtocol.m LabLoginFlow.c ProtocolTests.m -o protocol-test $(gnustep-config --base-libs)
./protocol-test "$source_dir"/tests/protocol-vectors.json
