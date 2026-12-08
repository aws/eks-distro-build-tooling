# Fails when the published image has an outdated OS package or a Go binary with a known vulnerability.
# `make release` runs it before skipping an unchanged build, so new CVEs trigger a rebuild.
ARG PUBLISHED_IMAGE
ARG GOLANG_IMAGE

FROM $PUBLISHED_IMAGE AS published
ARG GO_BINARIES=""
ARG IGNORED_PACKAGES="^$"
RUN set -e; \
    if command -v apk >/dev/null; then \
      apk update -q; OUTDATED="$(apk version -q -l '<' | grep -vE "${IGNORED_PACKAGES}" || true)"; \
    else \
      apt-get update -qq; OUTDATED="$(apt-get -s -qq dist-upgrade | grep '^Inst' | grep -vE "${IGNORED_PACKAGES}" || true)"; \
    fi; \
    if [ -n "${OUTDATED}" ]; then echo "outdated packages:"; echo "${OUTDATED}"; exit 1; fi; \
    mkdir /go-binaries; \
    for binary in ${GO_BINARIES}; do cp "${binary}" /go-binaries/; done

FROM --platform=$BUILDPLATFORM $GOLANG_IMAGE
ARG GOVULNCHECK_VERSION=v1.10.0
ARG GOPROXY=https://proxy.golang.org,direct
ENV GOPROXY=$GOPROXY
COPY --from=published /go-binaries /go-binaries
RUN set -e; \
    for binary in /go-binaries/*; do \
      [ -f "${binary}" ] || continue; \
      [ -x /usr/local/bin/govulncheck ] || GOBIN=/usr/local/bin go install golang.org/x/vuln/cmd/govulncheck@${GOVULNCHECK_VERSION}; \
      govulncheck -mode binary -scan module "${binary}"; \
    done
