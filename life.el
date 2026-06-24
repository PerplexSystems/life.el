(require 'lfe-mode nil t)
(require 'eros)

(declare-function life-jack-in "life-repl")
(declare-function life-switch-to-repl "life-repl")
(declare-function life-eval-last-sexp "life-eval")
(declare-function life-eval-region "life-eval")
(declare-function life-load-file "life-eval")

(defgroup life nil
  "CIDER-like interactive development for LFE."
  :prefix "life-"
  :group 'languages
  :link '(url-link :tag "Homepage" "https://github.com/PerplexSystems/life.el"))

(defcustom life-rebar3-command "rebar3"
  "Program used to invoke rebar3."
  :type 'string
  :group 'life)

(defcustom life-rebar3-repl-args '("lfe" "repl")
  "Arguments passed to `life-rebar3-command' to start the REPL.
The default starts the LFE REPL with the project's dependencies on
the code path."
  :type '(repeat string)
  :group 'life)

(defcustom life-repl-buffer-name "*life-repl*"
  "Name of the LIFE REPL comint buffer."
  :type 'string
  :group 'life)

(defcustom life-repl-prompt-regexp "^\\(?:([^)\n]*)\\)?lfe>+ *"
  "Regexp matching the LFE REPL prompt.
Used by comint to delimit output when redirecting evaluations."
  :type 'regexp
  :group 'life)

(defcustom life-eval-backend 'repl
  "How `C-c e' and friends send code for evaluation.

`repl'  -- redirect through the live `rebar3 lfe repl' process started
           by `life-jack-in'.  One node, shared deps and state, works
           out of the box.

`xrepl' -- talk to a running xrepl server over its MessagePack/TCP (or
           UNIX socket) protocol.  See life-xrepl.el and the
           `life-xrepl-*' customs.  Requires a reachable xrepl server."
  :type '(choice (const :tag "Reuse the rebar3 REPL" repl)
                 (const :tag "xrepl socket protocol" xrepl))
  :group 'life)

;;;; Keymap

(defvar life-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-c e")   #'life-eval-last-sexp)
    (define-key map (kbd "C-c C-e") #'life-eval-last-sexp)
    (define-key map (kbd "C-c C-r") #'life-eval-region)
    (define-key map (kbd "C-c C-k") #'life-load-file)
    (define-key map (kbd "C-c C-z") #'life-switch-to-repl)
    (define-key map (kbd "C-c M-j") #'life-jack-in)
    map)
  "Keymap for `life-mode'.")

;;;; Minor mode

;;;###autoload
(define-minor-mode life-mode
  "Minor mode for CIDER-like LFE development, layered on `lfe-mode'.

\\{life-mode-map}"
  :lighter " LIFE"
  :keymap life-mode-map
  :group 'life
  (when life-mode
    ;; lfe-ls completes module:function only when `:' is punctuation.
    (modify-syntax-entry ?: "." (syntax-table))))

(provide 'life)

(load-file "./life-repl.el")
(load-file "./life-eval.el")
(load-file "./life-xrepl.el")
(load-file "./life-theme.el")
(load-file "./life-lsp.el")

(require 'life-repl)
(require 'life-eval)
(require 'life-xrepl)
(require 'life-theme)
(require 'life-lsp)
