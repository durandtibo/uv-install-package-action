SHELL = /bin/bash

# .make/ is not exported in the release archive (see .gitattributes), so skip it when it is missing.
-include .make/all.mk

.PHONY: all
all: format lint test ## Format, lint and test

.PHONY: test-bats
test-bats: ## Run the bats tests of the shell scripts
	bats --recursive tests/bats/

.PHONY: install-deps
install-deps: ## Install the optional dependencies, skipping those without a wheel on free-threaded Python
	./dev/install_deps.sh

.PHONY: test-functional
test-functional: ## Run the functional tests (pytest)
	pytest tests/functional

.PHONY: test
test: test-bats ## Run the bats and pytest tests
	pytest

.PHONY: check-bats-assertions
check-bats-assertions: ## Check that the bats assertions do not pass vacuously on bash 3.2
	./dev/check_bats_assertions.sh

.PHONY: check-python
check-python: ## Check the formatting and the lint of the Python files (needs invoke)
	inv format.check-python
	inv lint.check-python

.PHONY: pre-commit
pre-commit: ## Run the pre-commit hooks on all files
	pre-commit run --show-diff-on-failure --color=always --all-files

.PHONY: check-export
check-export: ## Check that the archive has the files the action needs and ignores the unused directories
	./dev/check_export.sh

.PHONY: clean
clean: ## Remove generated caches
	rm -rf .pytest_cache .ruff_cache
	find . -name __pycache__ -type d -prune -exec rm -rf {} +
