SHELL := /bin/bash
.DEFAULT_GOAL := help

.PHONY: help doctor dev dev-daemon-restart dev-ios build-mobile-simulator lint-swift lint ci clean
.PHONY: build mobile-build test test-integration check foundation
.PHONY: perf perf-budget perf-startup

help: ## Show the supported development commands.
	@awk 'BEGIN {FS = ":.*## "; printf "Clair development commands:\n"} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-18s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

doctor: ## Check full Xcode and Swift format.
	@./scripts/doctor.sh

dev: ## Build and launch this checkout's Clair Dev (Ctrl-C to stop). Each git worktree runs its own instance.
	@./scripts/run-dev.sh

dev-daemon-restart: ## Rebuild and restart this checkout's dev daemon; its running `make dev` brings it back.
	@swift build --package-path . --product ClairDaemon
	@swift build --package-path . --product clair
	@source scripts/dev-env.sh && .build/arm64-apple-macosx/debug/clair daemon stop >/dev/null 2>&1 || true

dev-ios: ## Build and launch Clair Mobile in an iOS Simulator.
	@./scripts/run-mobile-simulator.sh

build-mobile-simulator: ## Build the Clair Mobile app for iOS Simulator.
	@./scripts/build-mobile-simulator.sh

build: ## Build every Clair core, macOS, mobile, and daemon target.
	@./scripts/foundation.sh build

mobile-build: ## Cross-build the Clair mobile app for the iOS Simulator SDK.
	@./scripts/foundation.sh mobile-build

test: ## Run the fast Clair core and application unit tests.
	@./scripts/foundation.sh test

test-integration: ## Run the slow real-subprocess/PTY/daemon Clair integration tests.
	@./scripts/foundation.sh test-integration

check: ## Validate the Clair package graph and v1 dependency boundary.
	@./scripts/foundation.sh check

foundation: check build test test-integration ## Run the complete Clair foundation lane.

perf-budget: ## Measure every operation against the 100 ms budget (BUDGET-OP-100).
	@./scripts/benchmarks/run-budget.sh

perf-startup: ## Measure bundled Release startup against half a Dock bounce.
	@./scripts/benchmarks/run-startup.sh

perf: perf-budget perf-startup ## Run the full Clair v2 performance budget gate.

lint-swift: ## Check Swift formatting.
	@swift format lint --recursive --parallel --strict apps/mobile/ClairMobileTests apps/mobile/ClairMobileUITests

lint: lint-swift ## Run all formatting and static checks.

ci: lint foundation build-mobile-simulator ## Run every check: lint, foundation and the iOS simulator build.

clean: ## Delete local build output (.build) unless a running process still uses it.
	@if pgrep -fl "$(CURDIR)/" || pgrep -xl 'swift-build|swift-test|swift-package|xcodebuild'; then \
		echo "clean: skipped — the processes above still use the build output"; exit 1; \
	fi
	@rm -rf .build packages/*/.build
