#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
xtool --version
xtool dev build --configuration release
app=xtool/LabID.app
# Apple ld can add an ad-hoc signature. Keep the distributable unsigned.
if [[ $(uname) == Darwin ]] && codesign -d "$app/LabID" 2>/dev/null; then
    codesign --remove-signature "$app/LabID"
fi
mkdir -p build
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/Payload"
cp -R "$app" "$work/Payload/"
cp ../LICENSE "$work/Payload/LabID.app/LICENSE"
(cd "$work" && zip -q -r LabID-unsigned.ipa Payload)
python3 verify-ipa.py "$work/LabID-unsigned.ipa" > "$work/validation.json"
mv "$work/LabID-unsigned.ipa" "$work/validation.json" build/
cat build/validation.json
