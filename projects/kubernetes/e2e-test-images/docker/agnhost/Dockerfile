# Builds /agnhost from the kubernetes commit upstream used, with every vulnerable Go module bumped,
# on the current Alpine 3.x; every other file is copied from the upstream image.
ARG BASE_IMAGE
ARG GOLANG_IMAGE
ARG RUNTIME_IMAGE

FROM --platform=$BUILDPLATFORM $GOLANG_IMAGE AS builder
ARG TARGETARCH
ARG KUBERNETES_COMMIT
ARG IMAGE_VERSION
ARG GOVULNCHECK_VERSION=v1.10.0
ARG GOPROXY=https://proxy.golang.org,direct
ENV GOPROXY=$GOPROXY GOWORK=off CGO_ENABLED=0

COPY build/build_agnhost.sh /build_agnhost.sh
RUN --mount=type=cache,target=/go/pkg/mod,sharing=locked \
    set -e; \
    export GOCACHE=/tmp/gocache GOFLAGS=-mod=mod; \
    GOBIN=/usr/local/bin go install golang.org/x/vuln/cmd/govulncheck@${GOVULNCHECK_VERSION}; \
    curl -sSfL "https://github.com/kubernetes/kubernetes/archive/${KUBERNETES_COMMIT}.tar.gz" -o /tmp/kubernetes.tar.gz; \
    mkdir /tmp/kubernetes; tar -xzf /tmp/kubernetes.tar.gz --strip-components=1 -C /tmp/kubernetes; rm /tmp/kubernetes.tar.gz; \
    /build_agnhost.sh /tmp/kubernetes /agnhost "${IMAGE_VERSION}" "${TARGETARCH}"; \
    if [ "${TARGETARCH}" = "$(go env GOHOSTARCH)" ]; then (cd /tmp/kubernetes/test/images/agnhost && go test -count=1 ./...); fi; \
    rm -rf /tmp/kubernetes /tmp/gocache /usr/local/bin/govulncheck

FROM $BASE_IMAGE AS upstream
RUN mkdir -p /var/registry

FROM $RUNTIME_IMAGE
ARG KUBERNETES_COMMIT
ARG IMAGE_VERSION

RUN apk --no-cache upgrade && \
    apk --no-cache add bind-tools curl netcat-openbsd iproute2 iperf bash util-linux-misc socat && \
    ln -s /usr/bin/iperf /usr/local/bin/iperf

COPY --from=upstream /coredns /coredns
EXPOSE 80 8080 8081 9376 5000
RUN mkdir /uploads
COPY --from=upstream /localhost.crt /localhost.crt
COPY --from=upstream /localhost.key /localhost.key
COPY --from=builder /agnhost /agnhost
COPY --from=upstream /var/registry /var/registry
RUN ln -s agnhost agnhost-2
RUN adduser -u 1000 -D user-defined-in-image && \
    addgroup -g 50000 group-defined-in-image && \
    addgroup user-defined-in-image group-defined-in-image

LABEL commit_id="${KUBERNETES_COMMIT}" \
      git_url="https://github.com/kubernetes/kubernetes/tree/${KUBERNETES_COMMIT}/test/images/agnhost" \
      image_version="${IMAGE_VERSION}"

ENTRYPOINT ["/agnhost"]
CMD ["pause"]
