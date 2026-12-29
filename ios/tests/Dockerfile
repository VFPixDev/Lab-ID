FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends clang libgnustep-base-dev make && rm -rf /var/lib/apt/lists/*
WORKDIR /test
COPY LabID/LabProtocol.m LabID/LabCore.h LabID/LabLoginFlow.h LabID/LabLoginFlow.c ./
COPY tests/ProtocolTests.m tests/protocol-vectors.json ./
# Only the Foundation-independent transport/policy is exercised here, not iOS LA/UI/Keychain.
RUN awk 'NR==1{print} /^NSData \*LabFrame/,/^@interface/{if($0!~/^@interface/)print}' LabCore.h > Protocol.h && sed -i 's/"LabCore.h"/"Protocol.h"/' LabProtocol.m ProtocolTests.m
RUN clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" LabProtocol.m LabLoginFlow.c ProtocolTests.m -o protocol-test $(gnustep-config --base-libs)
RUN ./protocol-test protocol-vectors.json
