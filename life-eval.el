(require 'comint)
(require 'eros)
(require 'life)
(require 'life-repl)

(declare-function life-xrepl-eval-sync "life-xrepl")

(defvar life--redirect-buffer-name " *life-redirect*"
  "Hidden buffer used to capture redirected REPL output.")

;;;; Backend: live rebar3 REPL (comint redirection)

(defun life--eval-via-repl (code)
  "Evaluate CODE in the live REPL and return the printed result string."
  (let ((proc (or (life-repl-ensure)
                  (user-error "No LIFE REPL; run `M-x life-jack-in'")))
        (out (get-buffer-create life--redirect-buffer-name)))
    (with-current-buffer out (erase-buffer))
    (with-current-buffer (process-buffer proc)
      (let ((comint-redirect-perform-sanity-check nil))
        (comint-redirect-send-command-to-process
         code life--redirect-buffer-name proc nil t)
        ;; Wait for the redirect to finish (a prompt reappears).
        (while (and (null comint-redirect-completed)
                    (accept-process-output proc 0.2)))))
    (with-current-buffer out
      (string-trim (buffer-string)))))

;;;; Dispatch

(defun life--eval-string (code)
  "Evaluate CODE via the configured backend and return the result string."
  (pcase life-eval-backend
    ('repl  (life--eval-via-repl code))
    ('xrepl (require 'life-xrepl)
            (life-xrepl-eval-sync code))
    (other  (user-error "Unknown `life-eval-backend': %S" other))))

(defun life--overlay (result &optional point)
  "Show RESULT inline as an eros-style overlay at POINT (default `point')."
  (let ((str (or result ""))
        (pt (or point (point)))
        (dur (if (boundp 'eros-eval-result-duration)
                 eros-eval-result-duration
               'command)))
    (cond
     ((fboundp 'eros--make-result-overlay)
      (eros--make-result-overlay str :where pt :duration dur))
     ((fboundp 'eros--eval-overlay)
      (eros--eval-overlay str pt))
     (t (message "%s" str)))
    str))

;;;; Interactive commands

(defun life--last-sexp-string ()
  "Return the source string of the sexp ending at point."
  (buffer-substring-no-properties
   (save-excursion (backward-sexp) (point))
   (point)))

;;;###autoload
(defun life-eval-last-sexp ()
  "Evaluate the LFE form before point and show the result inline."
  (interactive)
  (life--overlay (life--eval-string (life--last-sexp-string))))

;;;###autoload
(defun life-eval-region (beg end)
  "Evaluate the region between BEG and END and echo the result."
  (interactive "r")
  (let ((result (life--eval-string
                 (buffer-substring-no-properties beg end))))
    (life--overlay result end)
    (message "%s" result)))

;;;###autoload
(defun life-load-file (&optional file)
  "Compile and load the file backing the current buffer in the REPL.
With prefix, prompt for FILE.  Uses the REPL's `(c \"...\")'."
  (interactive
   (list (when current-prefix-arg (read-file-name "Load LFE file: "))))
  (let ((path (or file (buffer-file-name)
                  (user-error "Buffer is not visiting a file"))))
    (when (and (buffer-modified-p) (equal path (buffer-file-name)))
      (save-buffer))
    (let* ((module (file-name-sans-extension (file-name-nondirectory path)))
           (result (life--eval-string (format "(c \"%s\")" module))))
      (message "LIFE: %s" result))))

(provide 'life-eval)
