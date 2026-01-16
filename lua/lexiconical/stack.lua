--- Stack Module
---
--- This module defines a clean API layer of stack operations for both tables 
--- and strings. For semantic clarity, there are specialized stream (queue)
--- oriented versions, and a type-sensing smart version.
--- 
--- There is some redundancy, but this permits code to be more readable
--- and application-centric. Given code can take a stack-oriented POV
--- or a string streaming POV.
---
--- append and prepend: push operations from each side.
--- pop and pull: pop operations from each side.
---
--- The purpose is to make the programming work more like natural language
--- so the context can dictate overriding when you want to communicate in
--- a different way (pop from the tail, prepend backwards, whatever) should
--- the case demand it, but defaults should be intuitive.
local S = {
	patterns = {},
	table = {},
	string = {},
	smart = {},
	default_to = {},
}
S.table.stream = {}
S.string.stream = {}
S.smart.stream = {}
--- The patterns table is mostly strings with a few helper functions.
S.patterns.escape = "[%(%)%.%%%+%-%*%%[%^%$%]]"
S.patterns.whitespace = "%S+"
S.patterns.non_delim = "[^%s]+"
S.patterns.space = " "
S.patterns.newline = "\n"
S.patterns.arrow = "->"
S.patterns.head_match = "^%%s*(%s)%%s*%s?%%s*(.*)$"
S.patterns.tail_match = "^(.-)%%s*%s?%%s*(%s)%%s*$"
-- apply_escape ensures that a given pattern is escaped properly
function S.patterns.apply_escape(delimiter)
  return delimiter:gsub(S.patterns.escape, "%%%1")
end
-- The pop pattern incorporates delimiter and side for string parsing.
-- Note that return order depends on side head vs tail
function S.patterns.pop(delimiter, side)
	local delimiter = S.default_to.space(delimiter)
	local b = S.patterns.apply_escape(delimiter)
  local a
    if delimiter == " " or delimiter == "\n" then
        a = S.patterns.whitespace
    elseif delimiter == "" then
        a = "." 
    else
        a = "[^" .. b .. "]+"
    end
	if S.is_head(side) then
		return S.patterns.head_match:format(a, b)
	end
	return S.patterns.tail_match:format(b, a)
end
-- These default_to functions handle nils by replacing with sane defaults.
function S.default_to.space(delimiter)
	return (delimiter == nil) and " " or delimiter
end
function S.default_to.newline(delimiter)
	return (not delimiter or delimiter == "") and "\n" or delimiter
end
function S.default_to.head(side)
	return (not side or side == "") and "head" or side
end
function S.default_to.tail(side)
	return (not side or side == "") and "tail" or side
end
--- Cleaning functions
-- These let us ensure our code is readable, not riddled with nil checks.
-- We also handle swapping and concatenation here.
-- Note that even empty strings are truthy in lua.
-- In this section we use a, b, c to indicate order.
function S.is_empty(input)
	return not input or input == ""
end
function S.is_head(side)
	return S.default_to.head(side) == "head"
end
local function clean_atom(a)
	return a or ""
end
local function clean_pair(a, b)
	return clean_atom(a), clean_atom(b)
end
local function clean_swap(a, b)
	return clean_atom(b), clean_atom(a)
end
-- The second value is the delimiter. Delimiter may be an empty string.
local function concat_triple(a, b, c)
  if b == "" then return a .. c end
	return a .. b .. c
end
--- Table Stack API ---
-- Substitute these for lua table.insert and table.remove operations.
--
-- For some contexts, you may be operating at a level of abstraction where
-- the distinction should be ignored, in which case the smart API makes more 
-- sense. Directly using table or string is a way to communicate the distinction.
function S.table.push(value, stack, side)
	if S.is_empty(value) then
		return
	end
	if S.is_head(side) then
		table.insert(stack, 1, value)
	else
		table.insert(stack, value)
	end
end
function S.table.pop(stack, side)
	if S.is_head(side) then
		return clean_atom(table.remove(stack, 1))
	end
	return clean_atom(table.remove(stack))
end
--- String Stack API ---
-- This can do pretty much any string processing work.
-- It is mainly for head token oriented code.
-- You can override the delimiter for e.g. parsing brackets, pipes, colons etc.
--
-- Use these where head is implied and there is no table operation.
function S.string.push(value, stack, delimiter, side)
	local a, c = clean_pair(value, stack)
	local b = S.default_to.space(delimiter)
	if S.is_head(side) then
		return concat_triple(a, b, c)
	end
	return concat_triple(c, b, a)
end
function S.string.pop(stack, delimiter, side)
	if S.is_empty(stack) then
		return "", ""
	end
	local pattern = S.patterns.pop(delimiter, side)
	if S.is_head(side) then
		return clean_pair(stack:match(pattern))
	end
	return clean_swap(stack:match(pattern))
end
--- Smart Stack API ---
-- These are for contexts where the table/string distinction gets in the way
-- of readability. So use them when that is the case.
-- These connotatively imply head oriented stacks.
function S.smart.push(value, stack, delimiter, side)
	if type(stack) == "table" then
		S.table.push(value, stack, side)
		return stack
	end
	return S.string.push(value, stack, delimiter, side)
end
function S.smart.pop(stack, delimiter, side)
	if type(stack) == "table" then
		return S.table.pop(stack, side)
	end
	return S.string.pop(stack, delimiter, side)
end
--- Table Stream API ---
-- Here we introduce tables in a more lua like style, where insertion at the 
-- end is the default. The pop/push dichotomy implies head/tail by default,
-- and the prepend/append push operations insert at beginning/end of the table.
--
-- Note that tables can be more efficient than strings due to linked lists,
-- and can support key/value pairing with fast lookup.
function S.table.stream.pop(stack, side)
	return S.table.pop(stack, S.default_to.head(side))
end
function S.table.stream.pull(stack, side)
	return S.table.pop(stack, S.default_to.tail(side))
end
function S.table.stream.prepend(value, stack, side)
	S.table.push(value, stack, S.default_to.head(side))
end
function S.table.stream.append(value, stack, side)
	S.table.push(value, stack, S.default_to.tail(side))
end
--- String Stream API
-- The string stream operations make it easier process things similarly to
-- shell commands and so on. Note that there are copying and garbage collection
-- costs involved in lua string manipulation, so in some cases a table makes
-- more sense.
function S.string.stream.pop(stack, delimiter, side)
	return S.string.pop(stack, delimiter, S.default_to.head(side))
end
function S.string.stream.pull(stack, delimiter, side)
	return S.string.pop(stack, delimiter, S.default_to.tail(side))
end
function S.string.stream.prepend(value, stack, delimiter, side)
	return S.string.push(value, stack, delimiter, S.default_to.head(side))
end
function S.string.stream.append(value, stack, delimiter, side)
	return S.string.push(value, stack, delimiter, S.default_to.tail(side))
end
--- Smart Stream API
-- This is for cases where you want to simplify stream logic and let the
-- type checker be what determines how it is handled. For a function where
-- you invoke table and string appends with emphasis on logical flow, 
-- this can also make sense.
function S.smart.stream.pop(stack, delimiter, side)
	return S.smart.pop(stack, delimiter, S.default_to.head(side))
end
function S.smart.stream.pull(stack, delimiter, side)
	return S.smart.pop(stack, delimiter, S.default_to.tail(side))
end
function S.smart.stream.prepend(value, stack, delimiter, side)
	return S.smart.push(value, stack, delimiter, S.default_to.head(side))
end
function S.smart.stream.append(value, stack, delimiter, side)
	return S.smart.push(value, stack, delimiter, S.default_to.tail(side))
end
return S
