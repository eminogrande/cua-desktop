SHELL := /bin/bash
.PHONY: deps check upstream build test package all
all: check build test
.NOTPARALLEL:
deps:
	sudo apt-get update
	sudo apt-get install -y --no-install-recommends acl ca-certificates curl jq zstd qemu-utils qemu-system-x86 ovmf seabios genisoimage openssh-client python3-yaml shellcheck util-linux
check:
	bash tests/check.sh
upstream:
	bash scripts/fetch.sh --check
build:
	bash scripts/build.sh
test:
	bash tests/boot.sh dist/cua-desktop-24.04-amd64.qcow2 uefi headless
	bash tests/boot.sh dist/cua-desktop-24.04-amd64.qcow2 bios headless
	bash tests/boot.sh dist/cua-desktop-24.04-amd64.qcow2 uefi local
package:
	bash scripts/pack.sh
