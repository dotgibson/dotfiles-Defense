-- nvim/lua/gerrrt/config/parsers.lua
-- ─────────────────────────────────────────────────────────────────────────────
-- Our treesitter parsers win over the distro's.
--
-- openSUSE's neovim package ships no bundled parsers. It adds a runtime plugin of its own,
-- $VIMRUNTIME/plugin/tree-sitter-system.lua, which registers the ones packaged under
-- /usr/lib64/tree-sitter by explicit path. A language keeps the first parser registered for it
-- (vim.treesitter.language.add returns early after that), so the packaged one shadowed the one
-- nvim-treesitter had installed, while nvim-treesitter's QUERIES stayed in use. A query newer
-- than its parser is an error: `Invalid node type "h4"` from vimdoc on every key typed at `:`.
--
-- So register the installed parsers first. lazy.setup() is what sources the runtime plugins, so
-- this must run before it. The packaged parsers still fill in whatever is not installed.
-- Only a box that has that file pays for it: everywhere else the runtimepath already prefers
-- the installed parser, and loading them all here would be startup cost for nothing.
-- ─────────────────────────────────────────────────────────────────────────────
if vim.uv.fs_stat(vim.fs.joinpath(vim.env.VIMRUNTIME, "plugin", "tree-sitter-system.lua")) then
	local dir = vim.fs.joinpath(vim.fn.stdpath("data"), "site", "parser")
	for name in vim.fs.dir(dir) do
		local lang = name:match("^([%w_]+)%.so$")
		if lang then
			-- A parser that will not load is left for the packaged one to supply.
			pcall(vim.treesitter.language.add, lang, { path = vim.fs.joinpath(dir, name) })
		end
	end
end
