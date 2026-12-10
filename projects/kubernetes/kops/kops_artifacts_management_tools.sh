#!/usr/bin/env bash
# Copyright Amazon.com Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

set -e
set -o pipefail
set -x

BASE_DIRECTORY="$(git rev-parse --show-toplevel)"
PROJECT_DIRECTORY="$BASE_DIRECTORY/projects/kubernetes/kops"

OUTPUT_DIR="$PROJECT_DIRECTORY/output/kops"

KOPS_VERSION_TAG="$(sed 's/v//' "$PROJECT_DIRECTORY/GIT_TAG")"

KOPS_BINARIES_BASE_URL="https://artifacts.k8s.io/binaries/kops"

DNS_CONTROLLER="dns-controller"
KOPS_CONTROLLER="kops-controller"
KOPS_CHANNELS="kops-channels"
KUBE_APISERVER_HEALTHCHECK="kube-apiserver-healthcheck"
KOPS_IMAGES=("$DNS_CONTROLLER" "$KOPS_CONTROLLER" "$KOPS_CHANNELS" "$KUBE_APISERVER_HEALTHCHECK")

SUPPORTED_ARCHS=("arm64" "amd64")
KOPS_SUPPORTED_PLATFORMS=("linux" "darwin")
NODEUP_SUPPORTED_PLATFORMS=("linux")

SHA_SUFFIX=".sha256"
TARBALL_SUFFIX=".tar.gz"

UPSTREAM_OUTPUT_DIR="$PROJECT_DIRECTORY/output/upstream"
# These must match the kOps defaults for GIT_TAG because spec.assets.fileRepository remaps them to the artifacts bucket.
CONTAINERD_VERSION="2.3.6"
RUNC_VERSION="1.5.1"
ECR_CREDENTIAL_PROVIDER_VERSION="v1.31.7"

fetch_upstream_file_assets() {
  for ARCH in "${SUPPORTED_ARCHS[@]}"
  do
    local urls=(
      "https://github.com/containerd/containerd/releases/download/v${CONTAINERD_VERSION}/containerd-${CONTAINERD_VERSION}-linux-${ARCH}.tar.gz"
      "https://github.com/opencontainers/runc/releases/download/v${RUNC_VERSION}/runc.${ARCH}"
      "https://artifacts.k8s.io/binaries/cloud-provider-aws/${ECR_CREDENTIAL_PROVIDER_VERSION}/linux/${ARCH}/ecr-credential-provider-linux-${ARCH}"
    )
    for url in "${urls[@]}"
    do
      curl -fL --create-dirs -o "$UPSTREAM_OUTPUT_DIR/${url#https://*/}" "$url"
    done
  done
}

sync_upstream_file_assets_to_s3() {
  local artifact_bucket="${1?First argument is the target artifacts s3 bucket}"
  local dry_run="${2?Second argument is true for a dry run}"

  if [ "$dry_run" = "true" ]; then
    aws s3 cp "$UPSTREAM_OUTPUT_DIR" "s3://${artifact_bucket}/" --recursive --dryrun
  else
    aws s3 sync "$UPSTREAM_OUTPUT_DIR" "s3://${artifact_bucket}/"
  fi
}

fetch_kops_images() {
  for IMAGE in "${KOPS_IMAGES[@]}"
  do
      for ARCH in "${SUPPORTED_ARCHS[@]}"
      do
        local image_name="$IMAGE-${ARCH}${TARBALL_SUFFIX}"
        local image_output_dir="$OUTPUT_DIR/$KOPS_VERSION_TAG/images"
        local image_url="$KOPS_BINARIES_BASE_URL/$KOPS_VERSION_TAG/images/$image_name"
        local image_checksum_url="${image_url}${SHA_SUFFIX}"
        curl -fL --create-dirs -o "$image_output_dir/$image_name" "$image_url"
        curl -fL --create-dirs -o "$image_output_dir/${image_name}${SHA_SUFFIX}" "$image_checksum_url"
      done
  done
}

move_nodeup_binaries() {
  for ARCH in "${SUPPORTED_ARCHS[@]}"
  do
    for PLATFORM in "${NODEUP_SUPPORTED_PLATFORMS[@]}"
    do
      local binary_path="$PROJECT_DIRECTORY/kops/.build/dist/$PLATFORM/$ARCH/nodeup"
      local binary_upload_path="$OUTPUT_DIR/$KOPS_VERSION_TAG/$PLATFORM/$ARCH/nodeup.xz"
      mkdir -p "$(dirname "$binary_upload_path")"
      bash "$PROJECT_DIRECTORY/kops/tools/xz.sh" "$binary_path" "$binary_upload_path"
      sha256sum "$binary_upload_path" | cut -d " " -f 1 > "${binary_upload_path}${SHA_SUFFIX}"
    done
  done
}

move_kops_binaries() {
  for ARCH in "${SUPPORTED_ARCHS[@]}"
  do
    for PLATFORM in "${KOPS_SUPPORTED_PLATFORMS[@]}"
    do
      local binary_path="$PROJECT_DIRECTORY/kops/.build/dist/$PLATFORM/$ARCH/kops"
      local binary_upload_path="$OUTPUT_DIR/$KOPS_VERSION_TAG/$PLATFORM/$ARCH/kops"
      mkdir -p "$(dirname "$binary_upload_path")"
      cp "$binary_path" "$binary_upload_path"
      # While we're in here, we generate the checksums for the kops binaries and output them to the output dir
      sha256sum "$binary_path" | cut -d " " -f 1 >> "${binary_upload_path}${SHA_SUFFIX}"
    done
  done
}

sync_artifacts_to_s3() {
  local artifact_bucket=$1
  local src_dir=$2
  local dest_dir=$3
  local public_read=$4
  local dry_run=$5

  if [ $# -le 3 ] ; then
    echo "not enough parameters supplied!"
  fi

  if [ -z "$1" ] ; then
    echo "first parameter, target artifacts s3 bucket, is required!" && exit 1;
  fi

  if [ -z "$2" ] ; then
    echo "second parameter source directory is required!" && exit 1;
  fi

  if [ -z "$3" ] ; then
    echo "third parameter destination directory is required!" && exit 1;
  fi

  if [ -z "$4" ] ; then
    echo "fourth parameter, public read for s3, is required" && exit 1;
  fi

  if [ -z "$5" ] ; then
    echo "this is not a dry run!"
  fi

  public_acl_argument=""
  if [ "$public_read" = "true" ]; then
    public_acl_argument="--acl public-read"
  fi

  if [ "$dry_run" = "true" ]; then
  aws s3 cp $src_dir s3://${artifact_bucket}/${dest_dir} --recursive --dryrun ${public_acl_argument}
    else
  aws s3 sync $src_dir s3://${artifact_bucket}/${dest_dir} ${public_acl_argument}
fi
}
