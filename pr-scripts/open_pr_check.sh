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

REPO="$1"
PR_BRANCH="${2:-image-tag-update}"

SCRIPT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

if [ "$JOB_TYPE" != "periodic" ]; then
    exit 0
fi

if [ $REPO_OWNER = "aws" ]; then
    ORIGIN_ORG="eks-distro-pr-bot"
else
    ORIGIN_ORG=$REPO_OWNER
fi

cd ${SCRIPT_ROOT}/../../../${ORIGIN_ORG}/${REPO}

gh auth login --with-token < /secrets/github-secrets/token

PR_EXISTS=$(GH_PAGER='' gh pr list --json number,author,headRepositoryOwner -H "${PR_BRANCH}" --jq "[.[] | select(.author.login == \"${ORIGIN_ORG}\" and .headRepositoryOwner.login == \"${ORIGIN_ORG}\") | {number}]")
if [ "$PR_EXISTS" != "[]" ]; then
    if [ "${ALLOW_OPEN_PR:-false}" = "true" ]; then
        if [ "${SEED_FROM_OPEN_PR:-false}" = "true" ]; then
            PR_COUNT=$(jq length <<< "$PR_EXISTS")
            if [ "$PR_COUNT" != "1" ]; then
                echo "Found ${PR_COUNT} open PRs on ${PR_BRANCH}, please close all but one before building new images!"
                exit 1
            fi
            PR_NUMBER=$(jq -r '.[0].number' <<< "$PR_EXISTS")

            # The held PR records images that are already published, and merging it uncommitted keeps HEAD on main.
            JOB_CLONE="${SCRIPT_ROOT}/.."
            FETCHED=false
            for ATTEMPT in 1 2 3; do
                if git -C "$JOB_CLONE" fetch "https://github.com/${REPO_OWNER}/${REPO}.git" "pull/${PR_NUMBER}/head"; then
                    FETCHED=true
                    break
                fi
                sleep 5
            done
            if [ "$FETCHED" != "true" ]; then
                echo "Could not fetch open PR #${PR_NUMBER} on ${PR_BRANCH}, stopping before its tags are overwritten!"
                exit 1
            fi
            if ! git -C "$JOB_CLONE" -c user.name="EKS Distro PR Bot" -c user.email="aws-model-rocket-bots+eksdistroprbot@amazon.com" merge --no-commit --no-ff FETCH_HEAD; then
                git -C "$JOB_CLONE" merge --abort || true
                echo "Open PR #${PR_NUMBER} on ${PR_BRANCH} does not merge cleanly into main, please rebase or merge it before building new images!"
                exit 1
            fi
            cp "${JOB_CLONE}/EKS_DISTRO_TAG_FILE.yaml" ./EKS_DISTRO_TAG_FILE.yaml
        fi
        echo "There is an existing PR already open, it will be updated if anything changed"
        exit 0
    fi
    echo "There is an existing PR already open, please merge/close before building new images!"
    exit 1
fi
