# What it takes to compile Wine's PE modules. Debian sid for its mingw-w64:
# Wine 11 does not build with bookworm's. gettext gives kernelbase its
# translated error messages (configure only warns without msgfmt).
FROM docker.io/library/debian:sid

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        gcc-mingw-w64-i686 gcc-mingw-w64-x86-64 \
        flex bison pkg-config python3 gettext \
        ca-certificates curl patch xz-utils \
 && rm -rf /var/lib/apt/lists/*
