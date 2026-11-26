NVIM ?= nvim
CC ?= cc
MINI_VERSION ?= v0.18.0
YAML_PARSER_VERSION ?= v0.7.2
TELESCOPE_VERSION ?= v0.2.2
PLENARY_VERSION ?= v0.1.4

DEPS := deps
PARSER := $(DEPS)/site/parser/yaml.so
GRAMMAR := $(DEPS)/tree-sitter-yaml
RUN := $(NVIM) --headless --noplugin -u scripts/minimal_init.lua

.PHONY: deps test test_file lint format clean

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

test: deps
	$(RUN) -c "lua MiniTest.run()"

# make test_file FILE=tests/test_path.lua
test_file: deps
	$(RUN) -c "lua MiniTest.run_file('$(FILE)')"

lint:
	stylua --check lua plugin after scripts tests

format:
	stylua lua plugin after scripts tests

clean:
	rm -rf $(DEPS)
