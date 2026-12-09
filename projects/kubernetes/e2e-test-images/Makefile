# Rebuilds the upstream kubernetes e2e test images listed in IMAGES without known CVEs.
# `make release` rebuilds a tag only when its build inputs change or the published image has a fixable vulnerability.
IMAGE_REPO?=public.ecr.aws/eks-distro-build-tooling/e2e-test-images
IMAGE_NAME?=agnhost
IMAGE_TAG?=2.66.1
IMAGE?=$(IMAGE_REPO)/$(IMAGE_NAME):$(IMAGE_TAG)
BASE_IMAGE?=registry.k8s.io/e2e-test-images/$(IMAGE_NAME):$(IMAGE_TAG)

MAKE_DIR:=$(shell cd "$(dir $(lastword $(MAKEFILE_LIST)))" && pwd -P)
BASE_DIRECTORY:=$(abspath $(MAKE_DIR)/../../..)
GOLANG_MINOR?=$(shell cat $(MAKE_DIR)/GOLANG_VERSION)
GOLANG_FULL_VERSION?=$(shell yq '.golang.versions."GOLANG_$(GOLANG_MINOR)_FULL_VERSION"' $(BASE_DIRECTORY)/eks-distro-base/golang_versions.yaml)
GOLANG_IMAGE?=public.ecr.aws/eks-distro-build-tooling/golang:$(firstword $(subst -, ,$(GOLANG_FULL_VERSION)))-gcc-al23
GOVULNCHECK_VERSION?=v1.10.0

RUNTIME_IMAGE_TAG_agnhost=public.ecr.aws/docker/library/alpine:3
RUNTIME_IMAGE_TAG_glibc-dns-testing=public.ecr.aws/docker/library/debian:trixie-slim
RUNTIME_IMAGE_TAG_nginx=public.ecr.aws/docker/library/nginx:stable-alpine
GO_BINARIES_agnhost=/agnhost
IGNORED_PACKAGES_nginx=^nginx
RUNTIME_IMAGE_TAG?=$(RUNTIME_IMAGE_TAG_$(IMAGE_NAME))
RUNTIME_IMAGE?=$(RUNTIME_IMAGE_TAG)
GO_BINARIES?=$(GO_BINARIES_$(IMAGE_NAME))
IGNORED_PACKAGES?=$(or $(IGNORED_PACKAGES_$(IMAGE_NAME)),^$$)
KUBERNETES_COMMIT?=
UPSTREAM_COMMIT=docker buildx imagetools inspect $(BASE_IMAGE) --format '{{json .Image}}' | jq -er '."linux/amd64".config.Labels.commit_id'

BUILD_INPUTS=$(BASE_DIRECTORY)/scripts/image_build_inputs.sh
BUILD_INPUTS_LABEL:=$(shell $(BUILD_INPUTS) key)
BUILD_INPUT_FILES=$(MAKE_DIR)/Makefile $(MAKE_DIR)/GOLANG_VERSION $(MAKE_DIR)/docker/$(IMAGE_NAME)/Dockerfile \
	$(MAKE_DIR)/append_upstream_windows_manifests.sh $(sort $(wildcard $(MAKE_DIR)/build/*.sh)) $(BUILD_INPUTS)
BUILD_INPUTS_HASH?=
FORCE_BUILD?=false

IMAGE_PLATFORMS?=linux/amd64,linux/arm64
IMAGE_METADATA_FILE?=/tmp/$(subst /,-,$(IMAGE_NAME))-$(IMAGE_TAG)-metadata.json

FOREACH_IMAGE=failed=""; \
	while read -r name tag <&3; do \
		[ -n "$$name" ] || continue; \
		$(MAKE) -C $(MAKE_DIR) $(1) IMAGE_NAME=$$name IMAGE_TAG=$$tag || failed="$$failed $$name:$$tag"; \
	done 3< $(MAKE_DIR)/IMAGES; \
	if [ -n "$$failed" ]; then echo "$(1) failed for:$$failed"; exit 1; fi

define BUILDCTL
	COMMIT="$(KUBERNETES_COMMIT)"; [ -n "$$COMMIT" ] || COMMIT=$$($(UPSTREAM_COMMIT)); \
	buildctl \
		build \
		--frontend dockerfile.v0 \
		--opt platform=$(IMAGE_PLATFORMS) \
		--opt build-arg:BASE_IMAGE=$(BASE_IMAGE) \
		--opt build-arg:GOLANG_IMAGE=$(GOLANG_IMAGE) \
		--opt build-arg:RUNTIME_IMAGE=$(RUNTIME_IMAGE) \
		--opt build-arg:KUBERNETES_COMMIT=$$COMMIT \
		--opt build-arg:IMAGE_VERSION=$(IMAGE_TAG) \
		--opt build-arg:IMAGE_NAME=$(IMAGE_NAME) \
		--opt build-arg:GOVULNCHECK_VERSION=$(GOVULNCHECK_VERSION) \
		--progress plain \
		--local dockerfile=$(MAKE_DIR)/docker/$(IMAGE_NAME) \
		--local context=$(MAKE_DIR) \
		$(1)
endef

.PHONY: buildkit-check
buildkit-check:
	$(BASE_DIRECTORY)/scripts/buildkit_check.sh

.PHONY: local-image
local-image: buildkit-check
	$(call BUILDCTL,--output type=oci$(comma)oci-mediatypes=true$(comma)"name=$(IMAGE)"$(comma)dest=/dev/null)

.PHONY: image
image: buildkit-check
	$(call BUILDCTL,--opt label:$(BUILD_INPUTS_LABEL)=$(BUILD_INPUTS_HASH) --metadata-file $(IMAGE_METADATA_FILE) --output type=image$(comma)oci-mediatypes=true$(comma)"name=$(IMAGE_REPO)/$(IMAGE_NAME)"$(comma)push-by-digest=true$(comma)name-canonical=true$(comma)push=true)
	$(MAKE_DIR)/append_upstream_windows_manifests.sh $(IMAGE) $(BASE_IMAGE) $(IMAGE_METADATA_FILE)

.PHONY: vulncheck
vulncheck: buildkit-check
	buildctl \
		build \
		--frontend dockerfile.v0 \
		--opt platform=linux/amd64 \
		--opt build-arg:PUBLISHED_IMAGE=$(IMAGE) \
		--opt build-arg:GOLANG_IMAGE=$(GOLANG_IMAGE) \
		--opt build-arg:GOVULNCHECK_VERSION=$(GOVULNCHECK_VERSION) \
		--opt "build-arg:GO_BINARIES=$(GO_BINARIES)" \
		--opt "build-arg:IGNORED_PACKAGES=$(IGNORED_PACKAGES)" \
		--no-cache \
		--progress plain \
		--local dockerfile=$(MAKE_DIR)/docker/vulncheck \
		--local context=$(MAKE_DIR) \
		--output type=cacheonly

.PHONY: release-image
release-image:
	@COMMIT=$$($(UPSTREAM_COMMIT)) && \
	RUNTIME_DIGEST=$$(oras resolve $(RUNTIME_IMAGE_TAG)) && \
	BASE_DIGEST=$$(oras resolve $(BASE_IMAGE)) && \
	HASH=$$($(BUILD_INPUTS) hash --value $(IMAGE_NAME) --value $(IMAGE_TAG) --value $$COMMIT --value $(GOLANG_IMAGE) \
		--value $$RUNTIME_DIGEST --value $$BASE_DIGEST --value $(GOVULNCHECK_VERSION) \
		$(foreach file,$(BUILD_INPUT_FILES),--file $(file))) && \
	PUBLISHED=$$($(BUILD_INPUTS) label $(IMAGE)) && \
	if [ "$(FORCE_BUILD)" != "true" ] && [ -n "$$PUBLISHED" ] && [ "$$PUBLISHED" = "$$HASH" ]; then \
		if $(MAKE) vulncheck; then echo "$(IMAGE) is built from these inputs and has no fixable vulnerabilities, skipping build"; exit 0; fi; \
		echo "$(IMAGE) has fixable vulnerabilities, rebuilding"; \
	else \
		echo "$(IMAGE) build inputs changed from '$$PUBLISHED' to '$$HASH'"; \
	fi && \
	$(MAKE) image KUBERNETES_COMMIT=$$COMMIT BASE_IMAGE=$(BASE_IMAGE)@$$BASE_DIGEST RUNTIME_IMAGE=$(RUNTIME_IMAGE_TAG)@$$RUNTIME_DIGEST BUILD_INPUTS_HASH=$$HASH

.PHONY: build
build:
	@$(call FOREACH_IMAGE,local-image)

.PHONY: test
test: build

.PHONY: release
release:
	@$(call FOREACH_IMAGE,release-image)

.PHONY: check-upstream-images
check-upstream-images:
	$(MAKE_DIR)/check_upstream_images.sh $(MAKE_DIR)/IMAGES

comma:=,
