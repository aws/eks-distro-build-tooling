# Rebuilds the nginx e2e test image on the current upgraded nginx stable Alpine image.
ARG RUNTIME_IMAGE

FROM $RUNTIME_IMAGE
ARG KUBERNETES_COMMIT
ARG IMAGE_VERSION

RUN apk --no-cache upgrade

LABEL commit_id="${KUBERNETES_COMMIT}" \
      git_url="https://github.com/kubernetes/kubernetes/tree/${KUBERNETES_COMMIT}/test/images/nginx" \
      image_version="${IMAGE_VERSION}"
