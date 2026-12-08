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

# Builds /agnhost from kubernetes source, bumping every Go module govulncheck reports as vulnerable.
# Fails if a vulnerability remains that a module bump cannot fix.
set -o errexit -o nounset -o pipefail

SRC_DIR="$1"; OUT="$2"; VERSION="$3"; ARCH="$4"
MAX_ROUNDS="${MAX_ROUNDS:-6}"
cd "${SRC_DIR}"

build() {
  (cd test/images/agnhost && GOOS=linux GOARCH="${ARCH}" go build -buildvcs=false -trimpath \
    -ldflags "-w -X main.Version=${VERSION}" -o "${OUT}" .)
}

fixes() {
  govulncheck -mode binary -scan module -format json "${OUT}" | python3 -c '
import json, sys
dec = json.JSONDecoder(); buf = sys.stdin.read(); i = 0; want = {}
def key(v): return [int(x) if x.isdigit() else x for x in v.lstrip("v").replace("-", ".").split(".")]
while i < len(buf):
    while i < len(buf) and buf[i].isspace(): i += 1
    if i >= len(buf): break
    obj, i = dec.raw_decode(buf, i)
    f = obj.get("finding")
    if not f: continue
    mod = f["trace"][0]["module"]; fixed = f.get("fixed_version")
    if not fixed: print("NOFIX " + mod + " " + f["osv"]); continue
    if mod == "stdlib" or mod == "toolchain": print("STDLIB " + f["osv"] + " " + fixed); continue
    if mod not in want or key(fixed) > key(want[mod]): want[mod] = fixed
for m, v in sorted(want.items()): print(m + "@" + v)
'
}

for round in $(seq 1 "${MAX_ROUNDS}"); do
  build
  mapfile -t out < <(fixes)
  bumps=(); blocked=()
  for l in "${out[@]:-}"; do
    [ -z "${l}" ] && continue
    case "${l}" in STDLIB*|NOFIX*) blocked+=("${l}") ;; *) bumps+=("${l}") ;; esac
  done
  echo "round ${round}: ${#bumps[@]} module bumps, ${#blocked[@]} unfixable here"
  printf '  %s\n' "${bumps[@]:-}" "${blocked[@]:-}"
  if [ "${#bumps[@]}" -eq 0 ]; then
    if [ "${#blocked[@]}" -gt 0 ]; then
      echo "ERROR: vulnerabilities remain that a module bump cannot fix (bump GOLANG in golang_versions.yaml or wait for an upstream fix)"
      exit 1
    fi
    echo "govulncheck: no known vulnerabilities in ${OUT}"; go version "${OUT}"
    exit 0
  fi
  for b in "${bumps[@]}"; do
    mod="${b%@*}"; want="${b#*@}"
    have="$(go list -m -f '{{.Version}}' "${mod}" 2>/dev/null || echo v0.0.0)"
    if [ "$(printf '%s\n%s\n' "${have}" "${want}" | sort -V | tail -1)" != "${have}" ]; then
      go get "${mod}@${want}"
    fi
  done
done
echo "ERROR: still vulnerable after ${MAX_ROUNDS} rounds"; exit 1
