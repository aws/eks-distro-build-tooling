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

function retry() {
    local n=1
    local -r -i max="$1"; shift
    local delay=5
    while true; do
        "$@" && break || {
            if [[ $n -lt $max ]]; then
            ((n++))
            >&2 echo "Command failed. Attempt $n/$max:"
            sleep $delay;
            else
            >&2 echo "The command has failed after $n attempts."
            return 1
            fi
        }
    done
}

REPO="$1"
PR_BRANCH="${2:-image-tag-update}"

SCRIPT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

OTHER_CLONE_ROOT=${OTHER_CLONE_ROOT:-${SCRIPT_ROOT}/../../..}
if [ "$REPO_OWNER" = "aws" ]; then
    ORIGIN_ORG="eks-distro-pr-bot"
    UPSTREAM_ORG="aws"
else
    ORIGIN_ORG=$REPO_OWNER
    UPSTREAM_ORG=$REPO_OWNER
fi

if [ "$JOB_TYPE" = "presubmit" ]; then
    PR_BRANCH="image-update-branch"
fi

if [ ! -d ${OTHER_CLONE_ROOT}/${ORIGIN_ORG}/${REPO} ]; then
    git clone https://github.com/${ORIGIN_ORG}/${REPO}.git ${OTHER_CLONE_ROOT}/${ORIGIN_ORG}/${REPO}
fi

cd ${OTHER_CLONE_ROOT}/${ORIGIN_ORG}/${REPO}
if [ $(git branch --show-current) != $PR_BRANCH ]; then
    git config --global push.default current
    git config user.name "EKS Distro PR Bot"
    git config user.email "aws-model-rocket-bots+eksdistroprbot@amazon.com"
    git config remote.origin.url >&- || git remote add origin git@github.com:${ORIGIN_ORG}/${REPO}.git
    git config remote.upstream.url >&- || git remote add upstream https://github.com/${UPSTREAM_ORG}/${REPO}.git
    if [ "$REPO" = "eks-distro-build-tooling" ] && [ "$JOB_TYPE" = "presubmit" ]; then
        git fetch upstream pull/$PULL_NUMBER/head:image-update-branch
        git checkout $PR_BRANCH
    else
        retry 2 git fetch upstream
        BASE_REF=upstream/main
        if [ "$REPO" = "eks-distro-build-tooling" ]; then
            # Branch from the job's commit because create_pr.sh copies files from this clone.
            BASE_REF=$(git -C ${SCRIPT_ROOT}/.. rev-parse HEAD)
        fi
        git checkout $BASE_REF -b $PR_BRANCH
    fi
fi