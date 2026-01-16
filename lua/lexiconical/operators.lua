local M = {}
function M.get_operators(lex)
	local function pop_process()
		return lex.stack.table.pop(lex.process_stack)
	end
	local function push_process(v)
		lex.stack.table.push(v, lex.process_stack)
	end
	local function pull_arrow(s)
		return lex.stack.string.stream.pull(s, lex.stack.patterns.arrow)
	end
	return {
		["seq:"] = function()
			local current = pop_process()
			while not lex.stack.is_empty(current) do
				local head, tail = pull_arrow(current)
				push_process(head)
				current = tail
			end
      
		end,
    ["lua:"] = function()
        local code = pop_process()
        local f, err = loadstring(code)
        if not f then
            return lex.record_trace(err, "Lua Compiler")
        end

        local env = { lex = lex }
        setmetatable(env, { __index = _G })
        setfenv(f, env)

        local ok, res = pcall(f)
        
        if not ok then
            return lex.record_trace(res, "Lua Runtime Error")
        elseif type(res) == "string" and res ~= "" then
            push_process(res)
        end
    end,

		["vim:"] = function()
			pcall(vim.cmd, pop_process())
		end,

		["cmd:"] = function()
			vim.fn.system(pop_process())
		end,
	}
end

return M
