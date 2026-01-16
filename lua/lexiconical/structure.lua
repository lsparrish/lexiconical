-- lua/lexiconical/structure.lua
local M = {}
local stack = require('lexiconical.stack')

M.SYNTAX = {
	DEFINITION_SEPARATOR = " : ",
	BLOCK_DELIMITER      = ":::",
	IGNORE_LEADER        = "#",
	PROTOCOL_START       = "[",
}

M.is_empty = function(s) return stack.is_empty(s) end

M.is_comment = function(s)
	if M.is_empty(s) then return false end
	local first_char, _ = stack.string.pop(s, "")
	return first_char == M.SYNTAX.IGNORE_LEADER
end

M.is_header = function(s)
	if M.is_empty(s) or M.is_comment(s) then return false end
	local key, value = stack.string.pop(s, M.SYNTAX.DEFINITION_SEPARATOR)
	return key ~= "" and value ~= ""
end

M.is_block_start = function(s)
	if M.is_empty(s) then return false end
	local _, tail_word = stack.string.stream.pull(s, " ")
	return tail_word == M.SYNTAX.BLOCK_DELIMITER
end

M.is_block_end = function(s)
	if M.is_empty(s) then return false end
	local head_word, _ = stack.string.stream.pop(s, " ")
	return head_word == M.SYNTAX.BLOCK_DELIMITER
end

M.is_bracketed = function(s)
	if M.is_empty(s) then return false end
	local first_char, _ = stack.string.pop(s, "")
	return first_char == M.SYNTAX.PROTOCOL_START
end

M.is_immediate = function(s)
	local head, tail = stack.string.pop(s, ":")
	if head == "immediate" then return vim.trim(tail) end
	return nil
end

M.is_continuation = function(s)
	if not s then return false end
	return not (M.is_header(s) or M.is_comment(s) or M.is_empty(s) or M.is_block_end(s))
end

function M.parse_definition(line)
	if M.is_empty(line) or M.is_comment(line) then return nil, nil end
	local key, value = stack.string.pop(line, M.SYNTAX.DEFINITION_SEPARATOR)
	if key ~= "" then return vim.trim(key), vim.trim(value) end
	return nil, nil
end

function M.unwrap_block(lines)
	if #lines < 2 then return "" end
	local last_line = lines[#lines]
	local margin = last_line:match("^(%s*)") or ""
	local delta = #margin
	local clean_lines = {}
	for i, line in ipairs(lines) do
		if i > 1 and i < #lines then
			local content = line:sub(delta + 1)
			table.insert(clean_lines, content)
		end
	end
	return table.concat(clean_lines, "\n")
end

return M
