FROM --platform=linux/amd64 ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    bc bison build-essential ca-certificates cpio curl flex git kmod \
    libelf-dev libncurses5-dev libssl-dev lz4 python2 python3 xz-utils zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /opt/toolchains/clang-r383902 /opt/toolchains/aarch64-linux-android-4.9 && \
    curl -sL "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-11.0.0_r48/clang-r383902.tar.gz" \
      | tar -xz -C /opt/toolchains/clang-r383902 && \
    curl -sL "https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/+archive/refs/tags/android-11.0.0_r48.tar.gz" \
      | tar -xz -C /opt/toolchains/aarch64-linux-android-4.9 && \
    curl -sL "https://github.com/WireGuard/wireguard-linux-compat/archive/refs/heads/master.tar.gz" \
      | tar -xz -C /opt && mv /opt/wireguard-linux-compat-master /opt/wireguard-linux-compat
