return {
	"folke/noice.nvim",
	event = "VeryLazy",
	dependencies = {
		{
			"rcarriga/nvim-notify",
			opts = {
				timeout = 200,
				fps = 60,
				render = "compact",
				top_down = false,
				stages = "slide",
				on_open = vim.schedule_wrap(function()
					vim.api.nvim_exec_autocmds( -- emit our new User event
						"User",
						{ pattern = "NotifyFloatOpened", modeline = false }
					)
				end),
				on_close = vim.schedule_wrap(function()
					vim.api.nvim_exec_autocmds( -- emit our new User event
						"User",
						{ pattern = "NotifyFloatClosed", modeline = false }
					)
				end),
			},
		},
	},
	opts = {
		lsp = {
			progress = {
				enabled = false,
				view = "cmdline",
			},
		},
		presets = {
			long_message_to_split = true,
			lsp_doc_border = true,
		},
	},
	config = function(_, opts)
		require("noice").setup(opts)
		-- Workaround for https://github.com/folke/noice.nvim/issues/1009
		-- `:Telescope notify` re-renders a notification through nvim-notify's `notify.open`.
		-- noice's renderer used to reassign its captured `messages` upvalue while padding the
		-- message, so every re-render prepended more spaces and eventually made nui's extmark
		-- `end_col` exceed the buffer line: "Invalid 'end_col': out of range".
		-- Same logic as upstream, but the padded copy stays a local variable.
		local NotifyView = require "noice.view.backend.notify"
		local Util = require "noice.util"
		local NuiText = require "nui.text"

		function NotifyView:notify_render(messages, render, content)
			---@param config notify.Config
			return function(buf, notif, hl, config)
				self:get_render(config, render)(buf, notif, hl, config)
				Util.tag(buf, "notify")

				local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
				local text = table.concat(lines, "\n")
				local idx = content and text:find(content, 1, true) or nil

				if idx then
					local before = text:sub(1, idx - 1)
					local offset = #vim.split(before, "\n")
					local offset_col = #before:match "[^\n]*$"

					local msgs = messages
					if offset_col > 0 then
						msgs = vim.deepcopy(messages)
						table.insert(msgs[1]._lines[1]._texts, 1, NuiText((" "):rep(offset_col)))
					end

					self:render(buf, { offset = offset, highlight = true, messages = msgs })
				end

				local win = vim.fn.bufwinid(buf)
				if win ~= -1 then
					local width = config.minimum_width()
					for _, line in pairs(lines) do
						width = math.max(width, vim.str_utfindex(line))
					end
					width = math.min(config.max_width() or 1000, width)
					local height = math.min(config.max_height() or 1000, #lines)
					Util.win_apply_config(win, { width = width, height = height })
				end
			end
		end
	end,
}
