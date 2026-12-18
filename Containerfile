# Bluefin (stable) + i915 rebuilt with the Ice Lake HDMI hang fix.
# See README.md and patches/i915-vrr-skip-fixed-rr-timings.diff.

ARG BASE_IMAGE=ghcr.io/ublue-os/bluefin:stable

# Build scripts and files, kept out of the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files
COPY secureboot /secureboot
COPY cosign.pub /cosign.pub

# Throwaway stage: same base, so same kernel, config and compiler
FROM ${BASE_IMAGE} AS i915
ARG MOK_REQUIRED=1
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=secret,id=mok_key \
    --mount=type=tmpfs,dst=/tmp \
    MOK_REQUIRED=${MOK_REQUIRED} /ctx/build-i915.sh

# Final image
FROM ${BASE_IMAGE}
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=i915,source=/out,target=/i915 \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build.sh

RUN bootc container lint
