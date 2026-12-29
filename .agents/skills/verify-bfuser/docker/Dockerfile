FROM ubuntu:24.04

ARG BLOOD_VERSION=0.0.26
ARG BLOOD_HOST=linux-arm64
ARG BLOOD_SHA256=5dfb7513c951b806aa32caf6c2bfedefd07e509571634624f5f27062ad219870

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        clang \
        curl \
        fuse3 \
        git \
        passwd \
        util-linux \
    && rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    useradd -m -s /bin/bash fusertest1; \
    useradd -m -s /bin/bash fusertest2; \
    useradd -m -s /bin/bash fusertestnoallow; \
    if [ ! -e /etc/fuse.conf ]; then \
        printf '# /etc/fuse.conf - Configuration file for libfuse\n' > /etc/fuse.conf; \
    fi

RUN set -eux; \
    archive="blood-${BLOOD_VERSION}-${BLOOD_HOST}.tar.gz"; \
    base="https://github.com/anomalyco/blood/releases/download/v${BLOOD_VERSION}"; \
    download="/tmp/blood-download"; \
    toolchain="/opt/blood"; \
    mkdir -p "$download" "$toolchain"; \
    curl -fsSL "$base/$archive" -o "$download/$archive"; \
    curl -fsSL "$base/SHA256SUMS.txt" -o "$download/SHA256SUMS.txt"; \
    cd "$download"; \
    grep -Fx "${BLOOD_SHA256}  ${archive}" SHA256SUMS.txt > "${archive}.sha256"; \
    sha256sum -c "${archive}.sha256"; \
    tar -xzf "$archive" -C "$toolchain"; \
    test -x "$toolchain/blood"; \
    test -s "$toolchain/std-store/sysroot.k2"; \
    rm -rf "$download"

ENV PATH="/opt/blood:${PATH}"

RUN blood --version

WORKDIR /work

LABEL bfuser.verify=1
LABEL bfuser.verify.image=toolchain
