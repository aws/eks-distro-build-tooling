# Rebuilds glibc-dns-testing on the current upgraded Debian release; /coredns is copied from the upstream image.
ARG BASE_IMAGE
ARG RUNTIME_IMAGE

FROM $BASE_IMAGE AS upstream

FROM $RUNTIME_IMAGE
ARG KUBERNETES_COMMIT
ARG IMAGE_VERSION
ARG IMAGE_NAME

RUN apt-get update && \
    apt-get upgrade -y && \
    apt-get install -y --no-install-recommends dnsutils && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

COPY --from=upstream /coredns /coredns

LABEL commit_id="${KUBERNETES_COMMIT}" \
      git_url="https://github.com/kubernetes/kubernetes/tree/${KUBERNETES_COMMIT}/test/images/${IMAGE_NAME}" \
      image_version="${IMAGE_VERSION}"
