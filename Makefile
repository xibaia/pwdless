# Development tasks. `make check` is what runs everywhere: lint plus the unit tests, which never
# touch a real Keychain, a real ssh config or the network. `make test-integration` additionally
# needs macOS and Python; see tests/README.md.

PYTHON ?= python3
VENV := .venv
SHFMT_FLAGS := -p -i 2 -ci -sr

SH_SOURCES := bin/pwdless install.sh $(wildcard lib/*.sh lib/commands/*.sh)
BASH_SOURCES := contrib/agent-guard.sh tests/fixtures/security/security tests/fixtures/ssh/ssh \
	tests/fixtures/sshd/ssh tests/fixtures/askpass-from

.PHONY: check lint fmt test test-integration venv clean

# A half-finished venv must not look complete the next time.
.DELETE_ON_ERROR:

check: lint test

lint:
	shellcheck -s sh $(SH_SOURCES)
	shellcheck -s bash $(BASH_SOURCES)
	shfmt -d $(SHFMT_FLAGS) $(SH_SOURCES) $(BASH_SOURCES)
	fish -n completions/pwdless.fish
	zsh -n completions/_pwdless
	bash -n completions/pwdless.bash
	$(PYTHON) -m py_compile tests/sshd_stub.py

fmt:
	shfmt -w $(SHFMT_FLAGS) $(SH_SOURCES) $(BASH_SOURCES)

test:
	bats tests/test/unit

test-integration: venv
	PWDLESS_TEST_PYTHON=$(CURDIR)/$(VENV)/bin/python bats tests/test/integration

venv: $(VENV)/bin/python

$(VENV)/bin/python: tests/requirements.txt
	$(PYTHON) -m venv $(VENV)
	$(VENV)/bin/pip install -r $<
	@touch $@

clean:
	rm -rf $(VENV)
