// Copyright Amazon.com Inc. or its affiliates. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//	http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
package pkg

import (
	"testing"

	distrov1alpha1 "github.com/aws/eks-distro-build-tooling/release/api/v1alpha1"
)

func TestUpdateImageDigests(t *testing.T) {
	registry := "123456789012.dkr.ecr.us-west-2.amazonaws.com"
	apiserver := &distrov1alpha1.AssetImage{URI: registry + "/kubernetes/kube-apiserver:v1.38.0-eks-1-38-3"}
	csi := &distrov1alpha1.AssetImage{URI: "public.ecr.aws/csi-components/livenessprobe:v2.0.0"}
	table := map[string]*distrov1alpha1.Component{
		"kubernetes": {Assets: []distrov1alpha1.Asset{{Image: apiserver}, {Image: csi}}},
	}
	var gotRepo, gotTag string
	getDigest := func(repository, tag string) (string, error) {
		gotRepo, gotTag = repository, tag
		return "sha256:abc", nil
	}

	if err := UpdateImageDigests(getDigest, &ReleaseConfig{ContainerImageRepository: registry}, table); err != nil {
		t.Fatal(err)
	}
	if gotRepo != "kubernetes/kube-apiserver" || gotTag != "v1.38.0-eks-1-38-3" {
		t.Errorf("looked up %s:%s", gotRepo, gotTag)
	}
	if apiserver.ImageDigest != "sha256:abc" {
		t.Errorf("digest = %q", apiserver.ImageDigest)
	}
	if csi.ImageDigest != "" {
		t.Errorf("csi digest = %q, want skipped", csi.ImageDigest)
	}
}

func TestParsePrivateRegistry(t *testing.T) {
	registryId, region, err := parsePrivateRegistry("123456789012.dkr.ecr.us-west-2.amazonaws.com")
	if err != nil || registryId != "123456789012" || region != "us-west-2" {
		t.Errorf("got %q %q %v", registryId, region, err)
	}
	if _, _, err := parsePrivateRegistry("public.ecr.aws/eks-distro"); err == nil {
		t.Error("want error for public registry")
	}
}
