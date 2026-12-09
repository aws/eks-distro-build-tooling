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

# Adds to IMAGES every agnhost, glibc-dns-testing and nginx tag that a supported kubernetes branch (and master) uses.
# Run by the check-upstream-e2e-test-images periodic, which opens a PR with the change.
set -o errexit
set -o nounset
set -o pipefail

IMAGES_FILE="$1"
MIN_MINOR="${MIN_KUBERNETES_MINOR:-37}"
IMAGE_NAMES="agnhost glibc-dns-testing nginx"
RAW="https://raw.githubusercontent.com"

BRANCHES=$(curl -sSfL "${RAW}/aws/eks-distro/main/release/SUPPORTED_RELEASE_BRANCHES" \
  | awk -F- -v min="${MIN_MINOR}" '$1 == 1 && $2 >= min { print "release-" $1 "." $2 }')
if [ -z "${BRANCHES}" ]; then
  echo "No supported kubernetes branches at or above 1.${MIN_MINOR}"
  exit 1
fi

FOUND=""
for branch in ${BRANCHES} master; do
  MANIFEST=$(curl -sSfL "${RAW}/kubernetes/kubernetes/${branch}/test/utils/image/manifest.go")
  for name in ${IMAGE_NAMES}; do
    TAGS=$(echo "${MANIFEST}" | sed -nE "s#.*Config\{list\.PromoterE2eRegistry, \"${name}\", \"([^\"]+)\"\}.*#\1#p")
    if [ -z "${TAGS}" ]; then
      echo "${branch} test/utils/image/manifest.go has no ${name} image"
      exit 1
    fi
    for tag in ${TAGS}; do
      echo "${branch}: ${name} ${tag}"
      FOUND+="${name} ${tag}"$'\n'
    done
  done
done

printf '%s%s' "$(cat "${IMAGES_FILE}")"$'\n' "${FOUND}" | sed '/^$/d' | sort -u -k1,1 -k2,2V > "${IMAGES_FILE}.new"
mv "${IMAGES_FILE}.new" "${IMAGES_FILE}"
cat "${IMAGES_FILE}"
