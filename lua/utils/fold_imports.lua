-- clangd 的 textDocument/foldingRange 只会返回 `region` 类型(基于 documentSymbols),
-- 从不返回 `imports`, 所以 `#include` 块不会被 nvim-origami 的 autoFold 折叠。
-- 这里在 C/C++ 上包一层 foldexpr: 把连续的 `#include` 块算作一级 fold,
-- 其余行仍然交给 LSP(或 treesitter) 的 foldexpr, 不影响原有的代码折叠。
local M = {}

local filetypes = { c = true, cpp = true, objc = true, objcpp = true, cuda = true }
local pattern = "^%s*#%s*include"
local max_scan_lines = 400

---@type table<integer, { lines: table<integer, true>, groups: integer[][] }>
local cache = {}

local function scan(bufnr)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, max_scan_lines, false)
	local groups, current = {}, nil
	for i, line in ipairs(lines) do
		if line:find(pattern) then
			if current then
				current[2] = i
			else
				current = { i, i }
				groups[#groups + 1] = current
			end
		else
			current = nil
		end
	end

	local folded = {}
	for _, group in ipairs(groups) do
		-- 单个 #include 不值得折叠
		if group[2] > group[1] then
			for i = group[1], group[2] do
				folded[i] = true
			end
		end
	end
	cache[bufnr] = { lines = folded, groups = groups }
	return cache[bufnr]
end

---@param bufnr integer
local function base_foldexpr(bufnr, lnum)
	local provider = vim.b[bufnr].origami_folding_provider
	if provider == "lsp" then return vim.lsp.foldexpr(lnum) end
	if provider == "treesitter" then return vim.treesitter.foldexpr(lnum) end
	return "0"
end

---@param lnum integer
function M.foldexpr(lnum)
	local bufnr = vim.api.nvim_get_current_buf()
	local folds = cache[bufnr] or scan(bufnr)
	if folds.lines[lnum] then return "1" end
	local ok, level = pcall(base_foldexpr, bufnr, lnum)
	return ok and level or "0"
end

local function apply(bufnr)
	if not filetypes[vim.bo[bufnr].filetype] then return end
	local win = vim.fn.bufwinid(bufnr)
	if win == -1 or not vim.api.nvim_win_is_valid(win) then return end

	vim.api.nvim_win_call(win, function()
		vim.wo.foldmethod = "expr"
		vim.wo.foldexpr = "v:lua.require'utils.fold_imports'.foldexpr(v:lnum)"
		vim.wo.foldenable = true
		vim.wo.foldlevel = 99 -- 默认全开, 只显式关闭 include 块
		vim.wo.foldminlines = 1 -- 两行也能折
	end)

	for _, group in ipairs((cache[bufnr] or scan(bufnr)).groups) do
		local start, stop = group[1], group[2]
		if stop > start and vim.fn.foldclosed(start) == -1 then
			vim.api.nvim_win_call(win, function() pcall(vim.cmd, ("%d,%dfoldclose"):format(start, stop)) end)
		end
	end
end

---@param bufnr integer
function M.attach(bufnr)
	-- 等 nvim-origami / LSP 设好 foldexpr 之后再覆盖
	vim.schedule(function()
		if vim.api.nvim_buf_is_valid(bufnr) then apply(bufnr) end
	end)
end

function M.setup()
	local group = vim.api.nvim_create_augroup("user.fold-imports", { clear = true })
	vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter", "LspAttach" }, {
		group = group,
		callback = function(ctx) M.attach(ctx.buf) end,
	})
	-- 编辑后让缓存失效, 下次求值重新扫描
	vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "InsertLeave" }, {
		group = group,
		callback = function(ctx) cache[ctx.buf] = nil end,
	})
end

return M
