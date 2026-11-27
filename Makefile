NVIM ?= nvim
CC ?= cc
MINI_VERSION ?= v0.18.0
YAML_PARSER_VERSION ?= v0.7.2
TELESCOPE_VERSION ?= v0.2.2
PLENARY_VERSION ?= v0.1.4
YQ_VERSION ?= v4.54.2
YAMLLS_VERSION ?= 2.0.0

DEPS := deps
PARSER := $(DEPS)/site/parser/yaml.so
GRAMMAR := $(DEPS)/tree-sitter-yaml
RUN := $(NVIM) --headless --noplugin -u scripts/minimal_init.lua

# Real yq and yaml-language-server for tests/test_real_tools.lua (skipped when they're absent).
TOOLS := $(DEPS)/tools
YQ := $(TOOLS)/bin/yq
YAMLLS := $(TOOLS)/node_modules/.bin/yaml-language-server
OS := $(shell uname -s | tr '[:upper:]' '[:lower:]')
ARCH := $(shell uname -m | sed -e 's/x86_64/amd64/' -e 's/aarch64/arm64/')

.PHONY: deps tools test test_file test_tools demo lint format clean

CLONE := git -c advice.detachedHead=false clone --quiet --depth 1 --branch

deps: $(DEPS)/mini.nvim $(PARSER) $(DEPS)/telescope.nvim $(DEPS)/plenary.nvim

$(DEPS)/mini.nvim:
	$(CLONE) $(MINI_VERSION) https://github.com/nvim-mini/mini.nvim $@

# Only for tests/test_telescope.lua; the plugin itself doesn't need them.
$(DEPS)/telescope.nvim:
	$(CLONE) $(TELESCOPE_VERSION) https://github.com/nvim-telescope/telescope.nvim $@

$(DEPS)/plenary.nvim:
	$(CLONE) $(PLENARY_VERSION) https://github.com/nvim-lua/plenary.nvim $@

$(GRAMMAR):
	$(CLONE) $(YAML_PARSER_VERSION) https://github.com/tree-sitter-grammars/tree-sitter-yaml $@

# Neovim doesn't bundle the yaml parser, so build it from the grammar's generated C sources.
$(PARSER): | $(GRAMMAR)
	mkdir -p $(dir $@)
	$(CC) -shared -fPIC -O2 -I $(GRAMMAR)/src $(GRAMMAR)/src/parser.c $(GRAMMAR)/src/scanner.c -o $@

tools: $(YQ) $(YAMLLS)

$(YQ):
	mkdir -p $(dir $@)
	curl -fsSL -o $@ https://github.com/mikefarah/yq/releases/download/$(YQ_VERSION)/yq_$(OS)_$(ARCH)
	chmod +x $@

$(YAMLLS):
	npm install --silent --no-audit --no-fund --prefix $(TOOLS) yaml-language-server@$(YAMLLS_VERSION)

test: deps
	$(RUN) -c "lua MiniTest.run()"

# Only the tests against the real tools (fetches them first).
test_tools: deps tools
	$(RUN) -c "lua MiniTest.run_file('tests/test_real_tools.lua')"

# make test_file FILE=tests/test_path.lua
test_file: deps
	$(RUN) -c "lua MiniTest.run_file('$(FILE)')"

# The README GIFs, from demo/*.tape (needs vhs). demo/init.lua is the config they use.
DEMOS := navigate edit anchors convert
demo: deps
	@for t in $(DEMOS); do echo "demo/gifs/$$t.gif"; vhs demo/$$t.tape > /dev/null || exit 1; done

lint:
	stylua --check lua plugin after scripts tests demo playground

format:
	stylua lua plugin after scripts tests demo playground

clean:
	rm -rf $(DEPS)
