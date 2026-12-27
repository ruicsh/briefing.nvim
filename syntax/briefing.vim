" briefing.nvim syntax: highlight #context tokens, @resources, and URLs.
if exists("b:current_syntax")
  finish
endif

syn match BriefingUrl /\vhttps?:\/\/\S+/

syn match BriefingResource /\v(^|\s)\zs[@][A-Za-z0-9_.\/~^\\-]+(\s\\ [A-Za-z0-9_.\/~^\\-]+)*/

syn match BriefingContextSuboption /:[A-Za-z0-9_.\/~^\\-]*/ contained
syn match BriefingContext /#[A-Za-z][A-Za-z0-9_]*/ nextgroup=BriefingContextSuboption

highlight default link BriefingContext @keyword
highlight default link BriefingContextSuboption @comment
highlight default link BriefingResource @string
highlight default link BriefingUrl @markup.link.url

let b:current_syntax = "briefing"
