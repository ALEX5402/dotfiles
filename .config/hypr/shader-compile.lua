#!/usr/bin/env lua
-- Compile a HyDE screen shader into a single .frag for Hyprland.
-- Usage: lua shader-compile.lua <name>   (name without .frag; "disable" prints empty)
-- Mirrors HyDE's compile step (Configs/.local/lib/hyde/shaders.lua):
--   #version line first, then optional //!source= include (env-expanded),
--   then optional <name>.inc override from the shaders dir, then the
--   shader source itself (all inner #version lines stripped).
-- Output: ~/.cache/hypr/shaders/<name>.frag ; path printed on stdout.
local home = os.getenv("HOME")
local shader_dir = home .. "/.config/hypr/shaders"
local cache_dir = home .. "/.cache/hypr/shaders"
local name = arg and arg[1] or nil

if not name or name == "disable" then
	print("")
	return
end
if not name:match("^[%w%-]+$") then
	io.stderr:write("invalid shader name: " .. tostring(name) .. "\n")
	os.exit(1)
end

local function read_all(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local c = f:read("*a")
	f:close()
	return c
end

local env_fallback = {
	XDG_CACHE_HOME = home .. "/.cache",
	XDG_CONFIG_HOME = home .. "/.config",
	XDG_DATA_HOME = home .. "/.local/share",
	XDG_STATE_HOME = home .. "/.local/state",
}
local function expand_env(s)
	local function lookup(v)
		local val = os.getenv(v)
		if val == nil or val == "" then val = env_fallback[v] end
		return val or ""
	end
	s = s:gsub("%${([%w_]+)}", lookup)
	s = s:gsub("%$([%w_]+)", lookup)
	return s
end

local function strip_versions(content)
	local out = {}
	for line in (content .. "\n"):gmatch("([^\n]*)\n") do
		if not line:match("^%s*#version%s+") then
			out[#out + 1] = line
		end
	end
	return table.concat(out, "\n")
end

local src_path = shader_dir .. "/" .. name .. ".frag"
local src = read_all(src_path)
if not src then
	io.stderr:write("shader not found: " .. src_path .. "\n")
	os.exit(1)
end

local ver, source_include = nil, nil
for line in (src .. "\n"):gmatch("([^\n]*)\n") do
	if not ver then ver = line:match("^%s*#version%s+.+$") end
	if not source_include then
		local si = line:match("^%s*//%s*!source%s*=%s*(.-)%s*$")
		if si and si ~= "" then source_include = expand_env(si) end
	end
end

local parts = { ver or "#version 300 es", "" }

if source_include then
	local inc = read_all(source_include)
	if not inc then
		io.stderr:write("missing shader include: " .. source_include .. "\n")
		os.exit(1)
	end
	parts[#parts + 1] = strip_versions(inc)
	parts[#parts + 1] = ""
end

local override = read_all(shader_dir .. "/" .. name .. ".inc")
if override then
	parts[#parts + 1] = strip_versions(override)
	parts[#parts + 1] = ""
end

parts[#parts + 1] = strip_versions(src)

os.execute("mkdir -p '" .. cache_dir .. "'")
local out_path = cache_dir .. "/" .. name .. ".frag"
local f, err = io.open(out_path, "w")
if not f then
	io.stderr:write("cannot write compiled shader: " .. tostring(err) .. "\n")
	os.exit(1)
end
f:write(table.concat(parts, "\n"))
f:close()
print(out_path)
