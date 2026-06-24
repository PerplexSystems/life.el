(require 'comint)
(require 'life)

(defvar life-repl-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map comint-mode-map)
    map)
  "Keymap for `life-repl-mode'.")

(define-derived-mode life-repl-mode comint-mode "LIFE-REPL"
  "Major mode for the LIFE (LFE) REPL buffer."
  (setq-local comint-prompt-regexp life-repl-prompt-regexp)
  (setq-local comint-prompt-read-only t)
  (setq-local comint-use-prompt-regexp nil)
  ;; Make `:' punctuation here too, so completion sees module:function.
  (modify-syntax-entry ?: "." (syntax-table)))

(defun life-project-root (&optional dir)
  "Return the rebar3 project root above DIR (default `default-directory').
Signals a user error when no rebar.config is found."
  (or (locate-dominating-file (or dir default-directory) "rebar.config")
      (user-error "No rebar.config found above %s; not in a rebar3 project"
                  (abbreviate-file-name (or dir default-directory)))))

(defun life-repl-buffer ()
  "Return the LIFE REPL buffer, or nil if it does not exist."
  (get-buffer life-repl-buffer-name))

(defun life-repl-process ()
  "Return the live LIFE REPL process, or nil."
  (let ((buf (life-repl-buffer)))
    (and buf (get-buffer-process buf)
         (process-live-p (get-buffer-process buf))
         (get-buffer-process buf))))

;;;###autoload
(defun life-jack-in ()
  "Start (or reuse) the LIFE REPL with the project's dependencies loaded.
Runs `rebar3 lfe repl' from the rebar3 project root."
  (interactive)
  (let* ((default-directory (life-project-root))
         (buf (get-buffer-create life-repl-buffer-name)))
    (unless (comint-check-proc buf)
      (message "LIFE: starting %s %s in %s..."
               life-rebar3-command (string-join life-rebar3-repl-args " ")
               (abbreviate-file-name default-directory))
      (apply #'make-comint-in-buffer
             "life-repl" buf life-rebar3-command nil life-rebar3-repl-args)
      (with-current-buffer buf (life-repl-mode)))
    (pop-to-buffer buf)))

;;;###autoload
(defun life-switch-to-repl ()
  "Display the LIFE REPL buffer, starting it if necessary."
  (interactive)
  (if (life-repl-buffer)
      (pop-to-buffer (life-repl-buffer))
    (life-jack-in)))

(defun life-repl-ensure ()
  "Return a live REPL process, starting the REPL if needed."
  (or (life-repl-process)
      (progn (save-window-excursion (life-jack-in))
             ;; make-comint is async; give the node a moment to come up.
             (let ((proc (get-buffer-process (life-repl-buffer)))
                   (tries 0))
               (while (and proc (< tries 200)
                           (not (life--repl-ready-p)))
                 (accept-process-output proc 0.1)
                 (setq tries (1+ tries)))
               (life-repl-process)))))

(defun life--repl-ready-p ()
  "Return non-nil when the REPL buffer shows a prompt."
  (let ((buf (life-repl-buffer)))
    (and buf
         (with-current-buffer buf
           (save-excursion
             (goto-char (point-max))
             (forward-line 0)
             (looking-at-p life-repl-prompt-regexp))))))

(provide 'life-repl)
