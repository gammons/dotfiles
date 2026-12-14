HOST ?= $(shell hostname)
TOPLEVEL := .\#nixosConfigurations.$(HOST).config.system.build.toplevel
NVD := nix run --inputs-from . nixpkgs\#nvd --

.DEFAULT_GOAL := help
.PHONY: help check update build diff switch upgrade gc

help:
	@echo "make check    preview what 'make upgrade' would change (touches nothing)"
	@echo "make update   update flake.lock (nixpkgs, home-manager, ...)"
	@echo "make build    build the system for $(HOST) without switching"
	@echo "make diff     build, then list package changes vs the running system"
	@echo "make switch   build, show the diff, and switch to it (asks for sudo)"
	@echo "make upgrade  update + switch"
	@echo "make gc       delete generations older than 14 days and collect garbage"
	@echo "HOST=$(HOST) (override with HOST=...)"

# Builds against an updated lock written to a temp dir, so flake.lock stays as is.
check:
	@tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; \
	nix flake update --output-lock-file "$$tmp/flake.lock" && \
	out=$$(nix build --no-link --print-out-paths --no-write-lock-file \
		--reference-lock-file "$$tmp/flake.lock" '$(TOPLEVEL)') && \
	$(NVD) diff /run/current-system "$$out"

update:
	nix flake update

build:
	nix build --no-link '$(TOPLEVEL)'

diff:
	@out=$$(nix build --no-link --print-out-paths '$(TOPLEVEL)') && \
	$(NVD) diff /run/current-system "$$out"

switch: diff
	nixos-rebuild switch --sudo --flake '.#$(HOST)'
	@booted=$$(readlink /run/booted-system/kernel); current=$$(readlink /run/current-system/kernel); \
	if [ "$$booted" != "$$current" ]; then echo "Kernel changed: reboot to use it."; fi

upgrade: update switch

gc:
	sudo nix-collect-garbage --delete-older-than 14d
