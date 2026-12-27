local M = {}

--- Substitute every token in `text`, left to right, in one pass over the
--- original text. Replacement text is never rescanned, so token-like text
--- inside resolved content stays literal, and `%` in replacements is safe
--- (unlike `string.gsub` replacement strings).
---@param text string
---@param tokens briefing.Token[]  tokens in parse order
---@param replace fun(token: briefing.Token): string|nil  nil leaves the raw token
---@return string
function M.substitute(text, tokens, replace)
  local parts = {}
  local cursor = 1
  for _, token in ipairs(tokens) do
    -- Parsed tokens carry exact spans; only hand-built tokens (no span)
    -- fall back to the first literal occurrence at/after the cursor.
    ---@type integer
    local at = 0
    ---@type integer
    local span_end = 0
    if token.first and token.last and text:sub(token.first, token.last) == token.raw then
      at = token.first
      span_end = token.last
    else
      local found = text:find(token.raw, cursor, true)
      if found then
        at = found
        span_end = found + #token.raw - 1
      end
    end

    if at ~= 0 then
      parts[#parts + 1] = text:sub(cursor, at - 1)
      local replacement = replace(token)
      parts[#parts + 1] = replacement ~= nil and replacement or token.raw
      cursor = span_end + 1
    end
  end
  parts[#parts + 1] = text:sub(cursor)
  return table.concat(parts)
end

return M
