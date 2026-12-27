local M = {}

--- A parsed context token from the briefing buffer.
---@class briefing.Token
---@field type "context"   token kind (always "context" for # tokens)
---@field name string      token name, e.g. "buffer", "diagnostics"
---@field suboption? string  optional suboption, e.g. "diff", "all"
---@field raw string       the original token text, e.g. "#diff:buffer"
---@field first? integer   1-based byte index of the token start (from parse)
---@field last? integer    1-based byte index of the token end, inclusive

--- A token/@ref may start after punctuation, but not after a word character
--- (so `foo#buffer` and `user@example.com` are not tokens).
---@param text string
---@param pos integer  1-based index of the token start
---@return boolean
local function at_start_boundary(text, pos)
  if pos <= 1 then
    return true
  end
  local ch = text:sub(pos - 1, pos - 1)
  if ch:match("[%w_]") or ch == "#" or ch == "@" or ch == "/" or ch == "\\" then
    return false
  end
  local byte = ch:byte()
  return not (byte and byte >= 128)
end

--- A token may end before punctuation (`#buffer.`, `#file:a.lua,`), but not
--- before a word character or `-` (`#buffer-foo` is one identifier-like word).
---@param text string
---@param pos integer  1-based index of the first char after the token
---@return boolean
local function at_end_boundary(text, pos)
  if pos > #text then
    return true
  end
  local ch = text:sub(pos, pos)
  if ch:match("[%w_]") or ch == "-" or ch == "\\" then
    return false
  end
  local byte = ch:byte()
  return not (byte and byte >= 128)
end

--- Whether byte position `pos` lies inside a URL in `text` — i.e. the
--- whitespace-delimited word containing it contains `//` before `pos`
--- (covers `https://…/#frag`, `https://…/@path`, `www.…/@path`).
---@param text string
---@param pos integer  1-based index to test
---@return boolean
local function in_url(text, pos)
  local word_start = pos
  while word_start > 1 and text:sub(word_start - 1, word_start - 1):match("%s") == nil do
    word_start = word_start - 1
  end
  local prefix = text:sub(word_start, pos - 1)
  return prefix:find("//", 1, true) ~= nil
end

--- Scan a suboption/path tail: word chars plus `./_~^-`, including `\ `
--- escapes (the picker emits those for paths containing spaces).
--- Windows drive-letter (`C:/`, `C:` + backslash) and UNC/rooted paths
--- also carry `:` and `\` separators the generic class excludes.
---@param s string  text starting at the tail
---@return string tail
---@return integer length  bytes consumed
local function scan_tail(s)
  local is_windows_path = s:match("^%a:[/\\]") ~= nil or s:sub(1, 1) == "\\"
  local i = 1
  while i <= #s do
    local ch = s:sub(i, i)
    if ch == "\\" and s:sub(i + 1, i + 1) == " " then
      i = i + 2
    elseif is_windows_path and (ch == "\\" or (ch == ":" and i == 2)) then
      i = i + 1
    elseif ch:match("[%w%./_~^%-]") then
      i = i + 1
    else
      break
    end
  end
  return s:sub(1, i - 1), i - 1
end

--- Strip trailing sentence periods (`foo.lua...` -> `foo.lua`), keeping a
--- bare `..` or trailing `/..` parent segment intact.
---@param tail string
---@return string
---@return integer trimmed  number of bytes removed
local function trim_trailing_dots(tail)
  local trimmed = 0
  while #tail > 2 and tail:sub(-1) == "." and tail:sub(-3, -1) ~= "/.." do
    tail = tail:sub(1, -2)
    trimmed = trimmed + 1
  end
  return tail, trimmed
end

--- Convert @path references to #file:path format.
--- Matches @ followed by a file path (must contain / or . to distinguish from mentions).
---@param text string
---@return string
function M.preprocess_at_refs(text)
  -- Match @path where the path contains at least one / or . (file paths, not
  -- mentions). The @ must not touch a word character or sit inside a URL,
  -- and the path must end at a token boundary (punctuation is allowed).
  local result = text

  local pos = 1
  while pos <= #result do
    -- Find next @
    local at_pos = result:find("@", pos, true)
    if not at_pos then
      break
    end

    if not at_start_boundary(result, at_pos) or in_url(result, at_pos) then
      pos = at_pos + 1
      goto continue_pre
    end

    -- Match the path after @ (must contain / or . — or be a Windows
    -- drive/UNC path — to look like a path)
    local path = scan_tail(result:sub(at_pos + 1))
    if path == "" then
      pos = at_pos + 1
      goto continue_pre
    end
    local trimmed_path, trimmed = trim_trailing_dots(path)
    path = trimmed_path

    local looks_like_path = path:find("[./]") or path:match("^%a:[/\\]") or path:sub(1, 1) == "\\"
    if not looks_like_path then
      pos = at_pos + 1
      goto continue_pre
    end

    -- Character after the (trimmed) path must be a valid token boundary.
    local after_path_pos = at_pos + 1 + #path
    if trimmed == 0 and not at_end_boundary(result, after_path_pos) then
      pos = at_pos + 1
      goto continue_pre
    end

    -- Replace @path with #file:path, leaving any trimmed period behind.
    result = result:sub(1, at_pos - 1) .. "#file:" .. path .. result:sub(after_path_pos)

    pos = at_pos + 6 + #path -- First unconsumed char after `#file:` + path

    ::continue_pre::
  end

  return result
end

--- Parse all `#name` and `#name:suboption` tokens from a text string.
--- Tokens must not touch a word character on either side (so e.g.
--- "foo#bar" is not a token, but "#buffer." in a sentence is).
---@param text string
---@return briefing.Token[]
function M.parse(text)
  local tokens = {}
  local pos = 1
  while pos <= #text do
    -- Find the next `#`
    local hash_pos = text:find("#", pos, true)
    if not hash_pos then
      break
    end

    if not at_start_boundary(text, hash_pos) or in_url(text, hash_pos) then
      pos = hash_pos + 1
      goto continue
    end

    -- Match `#name` or `#name:suboption` starting at hash_pos + 1
    local after = text:sub(hash_pos + 1)
    local name, rest = after:match("^([%a][%w_]*)(.*)")
    if not name then
      pos = hash_pos + 1
      goto continue
    end

    -- Optionally match `:suboption` (path/revspec tail, trailing "." trimmed)
    local suboption = nil
    local token_end = hash_pos + #name -- points to last char of name
    local has_colon = (rest or ""):sub(1, 1) == ":"
    if has_colon then
      local tail = scan_tail((rest or ""):sub(2))
      tail = trim_trailing_dots(tail)
      suboption = tail ~= "" and tail or nil
      token_end = token_end + 1 + #tail
    end

    if not at_end_boundary(text, token_end + 1) then
      pos = hash_pos + 1
      goto continue
    end

    local raw_token = "#" .. name .. (suboption and (":" .. suboption) or (has_colon and ":" or ""))
    tokens[#tokens + 1] = {
      type = "context",
      name = name,
      suboption = suboption,
      raw = raw_token,
      first = hash_pos,
      last = token_end,
    }

    pos = token_end + 1
    ::continue::
  end

  return tokens
end

--- Substitute every token in `text`, left to right, in one pass over the
--- original text. Replacement text is never rescanned, so token-like text
--- inside resolved content stays literal, and `%` in replacements is safe
--- (unlike `string.gsub` replacement strings).
---@param text string
---@param tokens briefing.Token[]  tokens in parse order
---@param replace fun(token: briefing.Token): string|nil  nil leaves the raw token
---@return string
function M.substitute(text, tokens, replace)
  return require("briefing.context.substitute").substitute(text, tokens, replace)
end

--- Resolve a single token to its text content.
--- Returns nil if the token name has no registered resolver.
---@param token briefing.Token
---@param prev_winid? integer  window handle that was active before briefing opened
---@return string|nil
function M.resolve(token, prev_winid)
  if token.name == "buffer" then
    return require("briefing.context.buffer").resolve(prev_winid)
  elseif token.name == "buffers" then
    return require("briefing.context.buffers").resolve()
  elseif token.name == "selection" then
    return require("briefing.context.selection").resolve()
  elseif token.name == "diagnostics" then
    return require("briefing.context.diagnostics").resolve(token.suboption, prev_winid)
  elseif token.name == "diff" then
    return require("briefing.context.diff").resolve(token.suboption, prev_winid)
  elseif token.name == "file" then
    return require("briefing.context.file").resolve(token.suboption)
  elseif token.name == "quickfix" then
    return require("briefing.context.quickfix").resolve()
  elseif token.name == "filepath" then
    return require("briefing.context.filepath").resolve(token.suboption, prev_winid)
  end
  return nil
end

return M
