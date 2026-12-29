# SPDX-License-Identifier: GPL-2.0-or-later
# Debian 13, so the cross compiler matches the gcc 14.2 used for velvetOS kernels
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc-aarch64-linux-gnu libc6-dev-arm64-cross gcc libc6-dev make bc bison flex \
    libssl-dev libelf-dev python3 perl kmod cpio rsync xz-utils lz4 git ca-certificates \
    device-tree-compiler u-boot-tools vboot-kernel-utils \
 && rm -rf /var/lib/apt/lists/*
RUN apt-get update && apt-get install -y --no-install-recommends patch && rm -rf /var/lib/apt/lists/*
WORKDIR /work
