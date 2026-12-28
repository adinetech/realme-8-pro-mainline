FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    bc bison build-essential busybox-static ca-certificates cpio curl \
    device-tree-compiler dropbear-bin flex git iw kmod libelf-dev \
    libssl-dev lz4 openssl protection-domain-mapper python3 qrtr-tools \
    rfkill rmtfs rsync tqftpserv wpasupplicant xz-utils zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /opt/fw/ath10k/WCN3990/hw1.0 /opt/fw/qca /opt/fw/qcom && \
    curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/ath10k/WCN3990/hw1.0/firmware-5.bin" -o /opt/fw/ath10k/WCN3990/hw1.0/firmware-5.bin && \
    curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/ath10k/WCN3990/hw1.0/board-2.bin" -o /opt/fw/ath10k/WCN3990/hw1.0/board-2.bin && \
    curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/qca/crbtfw21.tlv" -o /opt/fw/qca/crbtfw21.tlv && \
    curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/qca/crnv21.bin" -o /opt/fw/qca/crnv21.bin && \
    curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/qcom/a630_gmu.bin" -o /opt/fw/qcom/a630_gmu.bin && \
    curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/qcom/a630_sqe.fw" -o /opt/fw/qcom/a630_sqe.fw && \
    curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/mediatek/mt7601u.bin" -o /opt/fw/mt7601u.bin
