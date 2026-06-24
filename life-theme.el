(require 'font-lock)

(defgroup life-theme nil
  "Rich, configurable syntax highlighting for LFE."
  :prefix "life-theme-"
  :group 'life)

;;;; A beautiful palette

(defcustom life-theme-palette
  '((special-form  . "#af5fff")   ; vivid violet
    (macro         . "#ff5fd7")   ; magenta
    (builtin       . "#5fd7ff")   ; bright cyan
    (function-name . "#5fafff")   ; azure
    (function-call . "#5fd7af")   ; teal
    (module        . "#875fff")   ; indigo
    (atom          . "#ffaf5f")   ; amber
    (keyword       . "#ffd75f")   ; gold
    (boolean       . "#ff875f")   ; orange
    (number        . "#afd75f")   ; lime
    (string        . "#5fd75f")   ; green
    (char          . "#87ffd7")   ; mint
    (variable      . "#d7d7ff")   ; lavender
    (operator      . "#ff5f87")   ; rose
    (binary        . "#ff87d7")   ; pink
    (map-key       . "#5fffd7")   ; aqua
    (guard         . "#ffaf87")   ; peach
    (comment       . "#6b7280")   ; slate gray
    (doc           . "#88c0d0")   ; frost blue
    (paren         . "#8a94a7"))  ; muted slate
  "Alist mapping LFE token roles to colors.
Change a value and run `life-theme-refresh' (or re-`life-theme-enable')
to update the matching face.  When set through Customize this happens
automatically."
  :type '(alist :key-type symbol :value-type color)
  :set (lambda (sym val)
         (set-default sym val)
         (when (fboundp 'life-theme-refresh) (life-theme-refresh)))
  :group 'life-theme)

(defcustom life-theme-use-bold t
  "When non-nil, emphasize structural roles (forms, macros, names) in bold."
  :type 'boolean
  :set (lambda (s v) (set-default s v)
         (when (fboundp 'life-theme-refresh) (life-theme-refresh)))
  :group 'life-theme)

(defcustom life-theme-use-italic t
  "When non-nil, render comments, docs and guards in italic."
  :type 'boolean
  :set (lambda (s v) (set-default s v)
         (when (fboundp 'life-theme-refresh) (life-theme-refresh)))
  :group 'life-theme)

;;;; ------------------------------------------------------------------
;;;; Faces
;;;; ------------------------------------------------------------------

(defface life-special-form-face '((t :inherit font-lock-keyword-face))
  "Face for LFE special forms (defun, let, case, ...)." :group 'life-theme)
(defface life-macro-face '((t :inherit font-lock-keyword-face))
  "Face for LFE macros." :group 'life-theme)
(defface life-builtin-face '((t :inherit font-lock-builtin-face))
  "Face for built-in functions / BIFs." :group 'life-theme)
(defface life-function-name-face '((t :inherit font-lock-function-name-face))
  "Face for names in function/macro definitions." :group 'life-theme)
(defface life-function-call-face '((t :inherit default))
  "Face for module-qualified and ordinary function calls." :group 'life-theme)
(defface life-module-face '((t :inherit font-lock-type-face))
  "Face for module names before `:'." :group 'life-theme)
(defface life-atom-face '((t :inherit font-lock-constant-face))
  "Face for quoted/bare atoms." :group 'life-theme)
(defface life-keyword-face '((t :inherit font-lock-keyword-face))
  "Face for keyword-like tokens and wildcards." :group 'life-theme)
(defface life-boolean-face '((t :inherit font-lock-constant-face))
  "Face for booleans and well-known status atoms." :group 'life-theme)
(defface life-number-face '((t :inherit default))
  "Face for numeric literals." :group 'life-theme)
(defface life-string-face '((t :inherit font-lock-string-face))
  "Face for string literals." :group 'life-theme)
(defface life-char-face '((t :inherit font-lock-string-face))
  "Face for character literals (#\\a)." :group 'life-theme)
(defface life-variable-face '((t :inherit font-lock-variable-name-face))
  "Face for variables." :group 'life-theme)
(defface life-operator-face '((t :inherit default))
  "Face for arithmetic/comparison/arrow operators." :group 'life-theme)
(defface life-binary-face '((t :inherit font-lock-constant-face))
  "Face for binary/bitstring syntax (#b(...))." :group 'life-theme)
(defface life-map-key-face '((t :inherit font-lock-constant-face))
  "Face for map syntax markers." :group 'life-theme)
(defface life-guard-face '((t :inherit font-lock-keyword-face))
  "Face for guard expressions (when ...)." :group 'life-theme)
(defface life-comment-face '((t :inherit font-lock-comment-face))
  "Face for comments." :group 'life-theme)
(defface life-doc-face '((t :inherit font-lock-doc-face))
  "Face for documentation strings." :group 'life-theme)
(defface life-paren-face '((t :inherit default))
  "Face for parentheses and brackets." :group 'life-theme)

(defconst life-theme--face-specs
  ;; (ROLE FACE &optional bold italic)
  '((special-form  life-special-form-face  bold)
    (macro         life-macro-face         bold)
    (builtin       life-builtin-face)
    (function-name life-function-name-face bold)
    (function-call life-function-call-face)
    (module        life-module-face        bold)
    (atom          life-atom-face)
    (keyword       life-keyword-face)
    (boolean       life-boolean-face       bold)
    (number        life-number-face)
    (string        life-string-face)
    (char          life-char-face)
    (variable      life-variable-face)
    (operator      life-operator-face)
    (binary        life-binary-face)
    (map-key       life-map-key-face)
    (guard         life-guard-face         nil italic)
    (comment       life-comment-face       nil italic)
    (doc           life-doc-face           nil italic)
    (paren         life-paren-face))
  "Mapping of palette ROLE to FACE plus optional bold/italic flags.")

(defun life-theme-refresh ()
  "Apply `life-theme-palette' (and the emphasis toggles) to the faces."
  (interactive)
  (dolist (spec life-theme--face-specs)
    (let* ((role  (nth 0 spec))
           (face  (nth 1 spec))
           (bold  (nth 2 spec))
           (italic (nth 3 spec))
           (color (cdr (assq role life-theme-palette))))
      (when color
        (set-face-attribute
         face nil
         :foreground color
         :weight (if (and bold life-theme-use-bold) 'bold 'normal)
         :slant  (if (and italic life-theme-use-italic) 'italic 'normal)))))
  ;; Re-fontify visible LFE buffers so changes show immediately.
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (derived-mode-p 'lfe-mode)
        (font-lock-flush) (font-lock-ensure)))))

;;;; ------------------------------------------------------------------
;;;; Token vocabulary
;;;; ------------------------------------------------------------------

(defcustom life-theme-special-forms
  '("defmodule" "defun" "defmacro" "defsyntax-rule" "defrecord" "deftype"
    "defspec" "define-function" "define-macro"
    "lambda" "match-lambda" "let" "let*" "letrec" "let-function"
    "letrec-function" "flet" "fletrec" "fun"
    "case" "if" "cond" "when" "unless" "receive" "after"
    "try" "catch" "begin" "progn" "prog1" "prog2"
    "do" "lc" "bc" "list-comp" "binary-comp"
    "quote" "backquote" "eval-when-compile" "include-lib" "include-file"
    "set" "andalso" "orelse")
  "LFE special forms / core syntax to highlight."
  :type '(repeat string) :group 'life-theme)

(defcustom life-theme-macros
  '("->" "?" "++" "--" "ets-ms" "qlc" "make" "ok?" "error?"
    "tref" "match-spec" "macroexpand" "macroexpand-1" "macroexpand-all")
  "LFE macros (non-special-form) to highlight."
  :type '(repeat string) :group 'life-theme)

(defcustom life-theme-builtins
  '("list" "tuple" "cons" "car" "cdr" "hd" "tl" "map" "binary"
    "length" "element" "setelement" "size" "byte_size" "bit_size"
    "tuple_to_list" "list_to_tuple" "atom_to_list" "list_to_atom"
    "integer_to_list" "list_to_integer" "float_to_list" "list_to_float"
    "is_atom" "is_list" "is_tuple" "is_integer" "is_float" "is_number"
    "is_binary" "is_bitstring" "is_boolean" "is_function" "is_pid"
    "is_port" "is_reference" "is_map" "is_record" "is_process_alive"
    "spawn" "spawn_link" "spawn_monitor" "self" "send" "exit" "throw"
    "error" "node" "nodes" "register" "whereis" "make_ref"
    "abs" "min" "max" "trunc" "round" "float" "apply" "funcall"
    "mref" "mset" "mupd" "map-get" "map-set" "map-update")
  "Built-in/BIF-like functions to highlight."
  :type '(repeat string) :group 'life-theme)

(defcustom life-theme-booleans
  '("true" "false" "ok" "error" "undefined" "nil" "infinity"
    "noreply" "reply" "stop" "EXIT" "DOWN" "normal")
  "Boolean and well-known status atoms to highlight."
  :type '(repeat string) :group 'life-theme)

;;;; ------------------------------------------------------------------
;;;; Font-lock rules
;;;; ------------------------------------------------------------------

(defun life-theme--opt (words)
  "Return an anchored regexp matching any of WORDS as a symbol."
  (concat "\\_<" (regexp-opt words t) "\\_>"))

(defvar life-theme--keywords nil
  "The `font-lock' keyword list installed by `life-theme-enable'.")

(defun life-theme--build-keywords ()
  "Construct the font-lock keyword rules from the token vocabulary."
  `(;; (defun NAME ...) / (defmacro NAME ...) -- the definition's name
    (,(concat "(\\(?:defun\\|defmacro\\|defsyntax-rule\\|define-function"
              "\\|define-macro\\)\\s-+\\(\\_<[^ \t\n()]+\\)")
     (1 'life-function-name-face))
    ;; Special forms, anchored just after an open paren.
    (,(concat "(\\s-*" (regexp-opt life-theme-special-forms t) "\\_>")
     (1 'life-special-form-face))
    ;; Guards: (when ...) gets its own emphasis.
    ("(\\s-*\\(when\\|where\\)\\_>" (1 'life-guard-face))
    ;; Macros.
    (,(life-theme--opt life-theme-macros) (1 'life-macro-face))
    ;; module:function -- colour the module, the colon and the call.
    ("\\_<\\([a-z][a-zA-Z0-9_]*\\)\\(:\\)\\([a-zA-Z0-9_!?*+/<>=-]+\\)"
     (1 'life-module-face) (2 'life-operator-face) (3 'life-function-call-face))
    ;; Booleans / status atoms (optionally quoted).
    (,(concat "'?" (life-theme--opt life-theme-booleans)) (1 'life-boolean-face))
    ;; Built-ins.
    (,(life-theme--opt life-theme-builtins) (1 'life-builtin-face))
    ;; Character literals: #\a  #\x41  #\space
    ("#\\\\\\(?:x[0-9a-fA-F]+\\|[a-zA-Z]+\\|.\\)" . 'life-char-face)
    ;; Binary / bitstring openers: #b(  #B(
    ("#[bB](" . 'life-binary-face)
    ;; Map opener: #m(  #M(  and map literal marker #(
    ("#[mM]?(" . 'life-map-key-face)
    ;; Based and plain numbers.
    ("#[0-9]+[rR][0-9a-zA-Z]+" . 'life-number-face)
    ("#[bBoOdDxX][0-9a-fA-F]+" . 'life-number-face)
    ("\\_<[+-]?[0-9]+\\(?:\\.[0-9]+\\)?\\(?:[eE][+-]?[0-9]+\\)?\\_>"
     . 'life-number-face)
    ;; Wildcards / keyword-ish tokens.
    ("\\_<_\\(?:[a-zA-Z0-9_-]*\\)?\\_>" . 'life-keyword-face)
    ;; Operators and arrows.
    ("\\(->\\|=>\\|<-\\|<=\\|>=\\|=:=\\|=/=\\|/=\\|==\\|\\+\\+\\|--\\)"
     . 'life-operator-face)
    ;; Quoted atoms (after the boolean/builtin rules so those win).
    ("'\\([a-z][a-zA-Z0-9_@-]*\\)" (1 'life-atom-face))))

;;;###autoload
(defun life-theme-enable ()
  "Apply the LIFE palette and install rich LFE font-lock rules.
Affects all current and future `lfe-mode' (hence `life-mode') buffers."
  (interactive)
  (require 'lfe-mode nil t)
  (life-theme-refresh)
  (setq life-theme--keywords (life-theme--build-keywords))
  (when (fboundp 'lfe-mode)
    (font-lock-add-keywords 'lfe-mode life-theme--keywords 'append))
  ;; Refontify open LFE buffers.
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (derived-mode-p 'lfe-mode)
        (font-lock-add-keywords nil life-theme--keywords 'append)
        (font-lock-flush) (font-lock-ensure))))
  (message "LIFE theme enabled"))

;;;###autoload
(defun life-theme-disable ()
  "Remove the LIFE font-lock rules from `lfe-mode' buffers."
  (interactive)
  (when (and (fboundp 'lfe-mode) life-theme--keywords)
    (font-lock-remove-keywords 'lfe-mode life-theme--keywords)
    (dolist (buf (buffer-list))
      (with-current-buffer buf
        (when (derived-mode-p 'lfe-mode)
          (font-lock-remove-keywords nil life-theme--keywords)
          (font-lock-flush) (font-lock-ensure)))))
  (message "LIFE theme disabled"))

(provide 'life-theme)
;;; life-theme.el ends here
