ARG GHC_VERSION=9.12.4

# Temporary workaround for LoongArch64 R_LARCH_B26 overflow when linking
# large static binaries: rebuild musl/gmp of the actual Alpine version with
# -mcmodel=medium, then copy the objects into the GHC build image.
FROM ghcr.io/loong64/alpine:3.24 AS b26-medium

RUN apk add --no-cache build-base m4 xz curl \
 && ALPINE_VERSION=$(cut -d. -f1-2 /etc/alpine-release) \
 && MUSL_VERSION=$(apk list --installed musl | sed -E 's/^musl-([0-9]+(\.[0-9]+)+)-r[0-9]+ .*/\1/') \
 && GMP_VERSION=$(apk search -x -v gmp-static | head -n1 | sed -E 's/^gmp-static-([0-9]+(\.[0-9]+)+)-r[0-9]+ .*/\1/') \
 && echo "alpine=$ALPINE_VERSION musl=$MUSL_VERSION gmp=$GMP_VERSION" \
 && cd /tmp \
 && curl -fsSL --retry 3 -O "https://distfiles.alpinelinux.org/distfiles/v${ALPINE_VERSION}/musl-${MUSL_VERSION}.tar.gz" \
 && curl -fsSL --retry 3 -O "https://distfiles.alpinelinux.org/distfiles/v${ALPINE_VERSION}/gmp-${GMP_VERSION}.tar.xz" \
 && tar xzf "musl-${MUSL_VERSION}.tar.gz" \
 && cd "musl-${MUSL_VERSION}" \
 && ./configure --prefix=/usr --syslibdir=/lib \
 && make -j"$(nproc)" CFLAGS="-O2 -mcmodel=medium" \
 && mkdir -p /out \
 && cp lib/crt1.o lib/crti.o lib/crtn.o lib/libc.a /out/ \
 && cd /tmp \
 && tar xf "gmp-${GMP_VERSION}.tar.xz" \
 && cd "gmp-${GMP_VERSION}" \
 && ./configure --disable-shared --enable-static --prefix=/usr CFLAGS="-O2 -std=gnu11 -mcmodel=medium" \
 && make -j"$(nproc)" \
 && cp .libs/libgmp.a /out/

FROM ghcr.io/loong64/ghc/ghc-musl:${GHC_VERSION} AS build

COPY --from=b26-medium /out/crt1.o /usr/lib/crt1.o
COPY --from=b26-medium /out/crti.o /usr/lib/crti.o
COPY --from=b26-medium /out/crtn.o /usr/lib/crtn.o
COPY --from=b26-medium /out/libc.a /usr/lib/libc.a
COPY --from=b26-medium /out/libgmp.a /usr/lib/libgmp.a

RUN git config --global --add safe.directory "*"
