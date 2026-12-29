#!/bin/sh
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
check_dir=$(mktemp -d)
trap 'rm -rf "$check_dir"' EXIT
clang -Wall -Wextra -Werror -std=c11 -I"$source_dir"/LabID "$source_dir"/LabID/LabLoginFlow.c "$source_dir"/tests/LoginFlowTests.c -lm -o "$check_dir/login-test"
"$check_dir/login-test"
