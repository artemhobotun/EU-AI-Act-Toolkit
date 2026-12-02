.DEFAULT_GOAL := help

IMAGE_NAME ?= eu-ai-act-toolkit:local
PORT ?= 8080

.PHONY: help validate build test docker-build docker-run all

help: ## Show available make targets
	@printf "EU-AI-Act-Toolkit — available targets:\n\n"
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

validate: ## Run frontmatter, link, toolkit quality, and HTML validation checks
	node .github/tools/scripts/validate-frontmatter.js
	node .github/tools/scripts/check-links.js
	bash .github/tools/scripts/check-toolkit-quality.sh
	npx --yes html-validate --config .github/tools/dev/htmlvalidate.json docs/*.html

build: ## Rebuild search index, API JSONs, versions registry, Excel worksheets, and starter pack
	cp .github/project/CHANGELOG.md docs/project/CHANGELOG.md
	node .github/tools/scripts/build-search.js
	node .github/tools/scripts/build-api.js
	node .github/tools/scripts/build-versions.js
	python3 .github/tools/scripts/build_worksheets.py
	bash .github/tools/scripts/build-starter-pack.sh

test: ## Run TypeScript quiz-engine unit tests
	npm --prefix .github/tools/quiz-engine test

docker-build: ## Build the local Docker image for the static site
	docker build -f .github/tools/docker/Dockerfile -t $(IMAGE_NAME) .

docker-run: docker-build ## Run the static site container on port 8080
	docker run --rm -p $(PORT):8080 $(IMAGE_NAME)

all: validate test build ## Run validate, test, and build sequentially
