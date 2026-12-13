// Copyright Amazon.com Inc. or its affiliates. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

package pkg

import (
	"strings"

	"github.com/aws/aws-sdk-go/aws"
	"github.com/aws/aws-sdk-go/aws/session"
	"github.com/aws/aws-sdk-go/service/ecr"
	"github.com/aws/aws-sdk-go/service/ecrpublic"
	"github.com/pkg/errors"
)

type ImageDigestGetter func(repository, tag string) (string, error)

func (r *ReleaseConfig) CreateDevReleaseClients() (ImageDigestGetter, error) {
	registryId, region, err := parsePrivateRegistry(r.ContainerImageRepository)
	if err != nil {
		return nil, err
	}
	session, err := session.NewSession(&aws.Config{
		Region: aws.String(region),
	})
	if err != nil {
		return nil, errors.Cause(err)
	}
	ecrClient := ecr.New(session)
	return func(repository, tag string) (string, error) {
		output, err := ecrClient.DescribeImages(&ecr.DescribeImagesInput{
			ImageIds:       []*ecr.ImageIdentifier{{ImageTag: aws.String(tag)}},
			RegistryId:     aws.String(registryId),
			RepositoryName: aws.String(repository),
		})
		if err != nil {
			return "", errors.Cause(err)
		}
		return *output.ImageDetails[0].ImageDigest, nil
	}, nil
}

func (r *ReleaseConfig) CreateProdReleaseClients() (ImageDigestGetter, error) {
	session, err := session.NewSessionWithOptions(session.Options{
		Config: aws.Config{
			Region: aws.String("us-east-1"),
		},
		Profile: "release-account",
	})
	if err != nil {
		return nil, errors.Cause(err)
	}
	ecrPublicClient := ecrpublic.New(session)
	return func(repository, tag string) (string, error) {
		output, err := ecrPublicClient.DescribeImages(&ecrpublic.DescribeImagesInput{
			ImageIds:       []*ecrpublic.ImageIdentifier{{ImageTag: aws.String(tag)}},
			RepositoryName: aws.String(repository),
		})
		if err != nil {
			return "", errors.Cause(err)
		}
		return *output.ImageDetails[0].ImageDigest, nil
	}, nil
}

func parsePrivateRegistry(registry string) (string, string, error) {
	parts := strings.Split(registry, ".")
	if len(parts) != 6 || parts[1] != "dkr" || parts[2] != "ecr" || parts[4] != "amazonaws" || parts[5] != "com" {
		return "", "", errors.Errorf("image repository %q is not a private ECR registry", registry)
	}
	return parts[0], parts[3], nil
}
