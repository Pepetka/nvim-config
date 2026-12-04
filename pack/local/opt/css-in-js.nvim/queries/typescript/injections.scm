; extends
; Extra styled-components TypeScript patterns not covered by nvim-treesitter's
; bundled typescript/injections.scm.

; The parser can wrap an instantiation in a non-null expression before a tagged template.
(call_expression
  function: (non_null_expression
    (instantiation_expression
      (call_expression
        function: (identifier) @_name
        (#eq? @_name "styled"))
      type_arguments: (type_arguments)))
  arguments: ((template_string) @injection.content
    (#offset! @injection.content 0 1 0 -1)
    (#set! injection.include-children)
    (#set! injection.language "styled")))

; TS and TSX can parse tagged generics as two binary expressions.
; The named inner expression lets Tree-sitter skip unrelated nodes when matching.
(_
  left: (binary_expression
    left: [
      (member_expression object: (identifier) @_name)
      (call_expression function: (identifier) @_name)
    ]
    operator: "<")
  operator: ">"
  right: (template_string) @injection.content
  (#eq? @_name "styled")
  (#offset! @injection.content 0 1 0 -1)
  (#set! injection.include-children)
  (#set! injection.language "styled"))
