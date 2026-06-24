
;;   * Build lfe-ls:  rebar3 as prod do clean,release,escriptize
;;     -> produces _build/prod/bin/lfe-ls
;;   * Point `life-lsp-server-path' at that executable.
;;   * lfe-ls needs the workspace to be a git repository; run `git init'
;;     in your project if it is not one already.
;;
;;   (setq life-lsp-server-path "/path/to/lfe-ls/_build/prod/bin/lfe-ls")
;;   (require 'life-lsp)
;;   ;; then either:
;;   (add-hook 'lfe-mode-hook #'lsp)      ;; lsp-mode
;;   ;; or, for eglot:
;;   (add-hook 'lfe-mode-hook #'eglot-ensure)

(require 'life)

(defcustom life-lsp-server-path "lfe-ls"
  "Path to the lfe-ls executable (the escriptized release)."
  :type 'string :group 'life)

(defun life-lsp--tcp-command (port)
  "Return the lfe-ls invocation listening on PORT (TCP transport)."
  (list life-lsp-server-path "--transport" "tcp" "--port" (number-to-string port)))

;;;; lsp-mode

(with-eval-after-load 'lsp-mode
  (add-to-list 'lsp-language-id-configuration '(lfe-mode . "lfe"))
  (lsp-register-client
   (make-lsp-client
    :new-connection (lsp-tcp-connection #'life-lsp--tcp-command)
    :activation-fn (lsp-activate-on "lfe")
    :major-modes '(lfe-mode)
    :priority -1
    :server-id 'lfe-ls)))

;;;; eglot

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               `(lfe-mode . (,life-lsp-server-path
                             "--transport" "tcp" "--port" :autoport))))

(provide 'life-lsp)
