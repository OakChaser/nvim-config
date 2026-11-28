return {
	"chrisgrieser/nvim-origami",
	event = "VeryLazy",
	opts = {
		useLspFoldsWithTreesitterFallback = { enabled = true },
		autoFold = {
			enabled = true,
			kinds = { "imports" }, -- Also support "comment"
		},
		foldtext = { enabled = true },
		foldKeymaps = { setup = false },
	},
	init = function()
		vim.opt.foldlevel = 99
		vim.opt.foldlevelstart = 99
	end,
	config = function(_, opts)
		require("origami").setup(opts)

		local group = vim.api.nvim_create_augroup("user.fold-imports-retry", { clear = true })
		vim.api.nvim_create_autocmd("LspAttach", {
			group = group,
			callback = function(ctx)
				local client = vim.lsp.get_clients({ bufnr = ctx.buf, id = ctx.data.client_id })[1]
				if not client or not client:supports_method "textDocument/foldingRange" then return end
				for _, delay in ipairs { 150, 500, 1200, 2500 } do
					vim.defer_fn(function()
						if not vim.api.nvim_buf_is_valid(ctx.buf) then return end
						local win = vim.fn.bufwinid(ctx.buf)
						if win == -1 then return end
						pcall(vim.lsp.foldclose, "imports", win)
					end, delay)
				end
			end,
		})

		require("utils.fold_imports").setup()
	end,
}
