local function is_vim(ctx)
	local proc = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
	local fg = proc and proc.foreground
	if not fg then
		return false
	end
	-- `name` is not always the executable's name, so check `argv0` too
	for _, s in ipairs({ fg.name or "", (fg.argv0 or ""):match("[^/]*$") }) do
		if s:match("^n?vim") then
			return true
		end
	end
	return false
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind("cmd+" .. key, "pane.split", { direction = direction })
	rex.bind("ctrl+" .. key, function(ctx)
		if is_vim(ctx) then
			return false
		end
		rex.session.focus_direction({ direction = direction })
		return true
	end)
end

rex.bind("cmd+shift+r", "client.tab.rename")

local SCRATCH = "scratch"
local TERMINAL = "com.superlogical.terminal"
local return_to = {} -- session + window -> pane that was focused

rex.action({
	name = "scratch_toggle",
	title = "Toggle Scratch Terminal",
	run = function(ctx, _)
		local listed, err = rex.session.list_blocks({})
		if not listed then
			error(err)
			return nil
		end

		-- Find the current tab using the block that invoked this action.
		local anchor
		for _, b in ipairs(listed.blocks) do
			if b.block_id == ctx.block_id then
				anchor = b
				break
			end
		end

		if not anchor or not anchor.window_id then
			error("Could not determine the current tab")
			return nil
		end

		local window_id = anchor.window_id
		local scratch_label = SCRATCH .. ":" .. window_id
		local return_key = ctx.session_id .. ":" .. window_id

		-- Find this tab's scratch terminal.
		local scratch
		for _, b in ipairs(listed.blocks) do
			if b.label == scratch_label then
				scratch = b
				break
			end
		end

		if scratch and scratch.placement == "placed" then
			local detached, detached_err = rex.session.detach_block({
				block_id = scratch.block_id,
			})
			if not detached then
				error(detached_err)
				return nil
			end

			-- Restore the pane that was focused when scratch opened.
			local back = return_to[return_key]
			if back then
				rex.session.focus_block({ block_id = back })
			end

			return detached
		end

		local anchor_id = ctx.block_id
		if ctx.block_id == nil then
			error("Block ID is nil")
		end
		anchor_id = anchor_id --[[@as string]]
		return_to[return_key] = anchor_id

		if not scratch then
			local pwd = rex.block.call(TERMINAL, "pwd", {
				block_id = anchor_id,
			})

			local cwd
			if pwd and pwd.pwd then
				cwd = pwd.pwd:gsub("^file://[^/]*", "")
				cwd = cwd:gsub("%%(%x%x)", function(h)
					return string.char(tonumber(h, 16))
				end)
			end

			local created, created_err = rex.session.new_block({
				flavor = "com.superlogical.terminal.shell",
				label = scratch_label,
				options = { cwd = cwd },
			})
			if not created then
				error(created_err)
				return nil
			end
			scratch = created
		end

		local placed, placed_err = rex.session.move_block({
			block_id = scratch.block_id,
			anchor_block_id = anchor_id,
		})
		if not placed then
			error(placed_err)
			return nil
		end

		local floated, floated_err = rex.session.float_block({
			block_id = scratch.block_id,
			bounds = { 0.1, 0.1, 0.8, 0.8 },
		})
		if not floated then
			error(floated_err)
			return nil
		end

		return rex.session.focus_block({
			block_id = scratch.block_id,
		})
	end,
})

rex.bind("alt+t", "scratch_toggle")
