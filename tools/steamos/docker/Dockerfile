# USB/adb/fastboot toolbox for the TB710FU tablet. The DSH bash sandbox has no
# /dev/bus/usb, so every device command runs in this privileged container instead
# (the docker daemon lives on the host and sees the real USB bus).
FROM debian:trixie
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
      adb fastboot android-sdk-platform-tools-common \
      openssh-client iproute2 iputils-ping curl ca-certificates procps \
      e2fsprogs util-linux less vim-tiny >/dev/null && rm -rf /var/lib/apt/lists/*
CMD ["sleep", "infinity"]
