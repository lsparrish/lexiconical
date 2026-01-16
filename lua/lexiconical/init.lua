local M = {}
M.stack     = require("lexiconical.stack")
M.structure = require("lexiconical.structure")
local OPERATORS = require("lexiconical.operators").get_operators(M)
-- --- STATE & TRACING ---
M.registry      = {}
M.registry_keys = {}
M.process_stack = {}
M.trace_log     = {}
function M.record_trace(msg, label)
	table.insert(M.trace_log, string.format("[%s] %s", label or "DEBUG", tostring(msg)))
end
function M.show_trace()
	M.create_window(M.trace_log, "TRACE LOG")
end
--- STACK HELPERS ---
local function pop_process()
	return M.stack.table.pop(M.process_stack)
end
local function push_process(v)
	M.stack.table.push(v, M.process_stack)
end
local function token_pop(s, d)
	return M.stack.string.pop(s, d)
end
local function push_action(k, v)
	if not M.registry[k] then
		M.stack.table.push(k, M.registry_keys, "tail")
	end
	M.registry[k] = v
end
-- --- 4. THE PROCESSOR ---
function M.process(input)
	if M.stack.is_empty(input) then return end
	push_process(input)
	local iters = 0
	while #M.process_stack > 0 and iters < 5000 do
		iters = iters + 1
		local current = pop_process()
		if not M.structure.is_comment(current) and not M.structure.is_empty(current) then
			local head, tail = token_pop(current)
			if head ~= "" then
				local op = OPERATORS[head]
				if op then
					if tail ~= "" then push_process(tail) end
					op()
				elseif M.registry[head] then
					if tail ~= "" then push_process(tail) end
					push_process(M.registry[head])
        else
          M.record_trace("Unknown token: " .. head, "PROCESSOR")
				end
			end
		end
	end
end
-- --- 6. MANIFEST LOADING ---
local function load_manifest(path)
	local target_path = vim.fn.expand(path or M.MANIFEST_PATH)
	if vim.fn.filereadable(target_path) == 0 then
		return
	end
	local lines = vim.fn.readfile(target_path)
	local i = 1
	local immediates = {}
	while i <= #lines do
		local line = lines[i]:gsub("%%DATA", M.DATA_PATH)
		local key, value = M.structure.parse_definition(line)
		if key == "INCLUDE" then
			load_manifest(M.DATA_PATH .. "/" .. value)
		elseif key then
			if M.structure.is_block_start(value) then
				local body = { value }
				i = i + 1
				while i <= #lines and not M.structure.is_block_end(lines[i]) do
					table.insert(body, lines[i])
					i = i + 1
				end
				if lines[i] then table.insert(body, lines[i]) end
				value = M.structure.unwrap_block(body)
			end
			push_action(key, value)
			local immediate_action = M.structure.is_immediate(value)
			if immediate_action then
				table.insert(immediates, immediate_action)
			end
		end
		i = i + 1
	end
	for _, action in ipairs(immediates) do
		M.process(action)
	end
end
-- --- 7. UI MANAGEMENT ---
M.win_config = { relative = "editor", width = 80, height = 20, row = 10, col = 10, border = "rounded" }
function M.create_window(lines, title, enter)
	local buf = vim.api.nvim_create_buf(false, true)
	local content = {}
	local input = type(lines) == "table" and lines or { tostring(lines) }
	for _, item in ipairs(input) do
		for _, l in ipairs(vim.split(tostring(item), "\n")) do
			table.insert(content, " " .. l)
		end
	end
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, content)
	local cfg = vim.deepcopy(M.win_config)
	cfg.title = " " .. (title or "LOG") .. " "
	local win = vim.api.nvim_open_win(buf, enter ~= false, cfg)
	vim.keymap.set("n", "q", function()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
	end, { buffer = buf })
	return buf, win
end
function M.report_error(err, context)
	M.create_window({ "[ERROR] in " .. context, err }, "ERROR")
end
function M.get_visible_keys()
	local visible_keys = {}
	for _, key in ipairs(M.registry_keys) do
		if not M.structure.is_bracketed(key) then
			table.insert(visible_keys, key)
		end
	end
	return visible_keys
end
function M.initialize_registry()
	M.registry = {}
	M.registry_keys = {}
	load_manifest()
end
function M.show_actions()
	local original_win = vim.api.nvim_get_current_win()
	local visible_keys = M.get_visible_keys()

	-- UI Layout Logic
	local old_cfg = M.win_config
	M.win_config = vim.tbl_extend("force", old_cfg, { width = 30 })
	local buf, win = M.create_window(visible_keys, " ACTION PICKER ", true)
	M.win_config = old_cfg

	-- Preview Window Logic
	local p_buf, p_win = M.create_window({}, " PREVIEW ", false)
	local cfg = vim.api.nvim_win_get_config(win)
	vim.api.nvim_win_set_config(p_win, {
		relative = "editor",
		row = cfg.row,
		col = cfg.col + cfg.width + 2,
		width = math.min(vim.o.columns - (cfg.col + cfg.width + 4), 60),
	})

	local function update_preview()
		local key = visible_keys[vim.api.nvim_win_get_cursor(win)[1]]
		if key and M.registry[key] then
			vim.api.nvim_buf_set_lines(p_buf, 0, -1, false, vim.split(M.registry[key], "\n"))
		end
	end
	vim.api.nvim_create_autocmd("CursorMoved", { buffer = buf, callback = update_preview })
	update_preview()
	local function close_all()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
		if vim.api.nvim_win_is_valid(p_win) then
			vim.api.nvim_win_close(p_win, true)
		end
	end
	vim.keymap.set("n", "q", close_all, { buffer = buf })
	vim.keymap.set("n", "<CR>", function()
		local sel = visible_keys[vim.api.nvim_win_get_cursor(win)[1]]
		close_all()
		if vim.api.nvim_win_is_valid(original_win) then
			vim.api.nvim_set_current_win(original_win)
		end
		M.process(sel)
	end, { buffer = buf })
end
function M.open()
	M.initialize_registry()
	M.show_actions()
end
M.setup = function(opts)
	M.ROOT_PATH = opts.plugin_root
	M.DATA_PATH = opts.plugin_root .. "/data"
	M.MANIFEST_PATH = M.DATA_PATH .. "/actions.txt"
	local function complete_lex(ArgLead, CmdLine, CursorPos)
		if not M.registry then
			M.initialize_registry()
		end
		local items = {}
		local is_bracketed_search = ArgLead:sub(1, 1) == "["
		for _, key in ipairs(M.registry_keys) do
			if is_bracketed_search then
				if key:sub(1, 1) == "[" and key:find(ArgLead, 1, true) then
					table.insert(items, key)
				end
			else
				if key:sub(1, 1) ~= "[" and key:find(ArgLead, 1, true) then
					table.insert(items, key)
				end
			end
		end
		table.sort(items)
		return items
	end
	vim.api.nvim_create_user_command("Lex", function(command_data)
		M.process(table.concat(command_data.fargs, " "))
	end, {
		nargs = "+",
		complete = complete_lex,
	})
	vim.keymap.set({ "n", "v" }, "<leader>/", M.open)
end
return M
